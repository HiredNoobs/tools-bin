import QtQuick
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Settings › Appearance, in place of nwg-look, qt6ct and Kvantum Manager: dark or light, the
// GTK and Qt (Kvantum) styles, icons, cursor, fonts (Qt can have its own), Qt's file chooser
// and the wallpaper. Applied to every toolkit at once (see Appearance). Also presets that set
// several at once (see Presets), the colour scheme (see ColourScheme) and the picture on the
// lock and login screens (see LockShare).
Column {
    id: root

    spacing: 24

    Component.onCompleted: Appearance.refresh()

    // Themes installed while it's open show up
    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: Appearance.rescan()
    }

    // Toolkits set apart by other tools (nwg-look, qt6ct)
    Banner {
        tone: "warning"
        text: Appearance.mismatched ? `Some apps don't use the choices below (another tool or an older change set them):\n${Appearance.mismatches.map(m => `• ${m}`).join("\n")}\n"Use everywhere" gives them the choices below too.` : ""

        PanelButton {
            label: "Use everywhere"
            highlighted: true
            onClicked: Appearance.applyAll()
        }
    }

    SettingsGroup {
        title: "Presets"

        Flow {
            x: 16
            width: parent.width - 32
            spacing: 10
            topPadding: 16
            bottomPadding: 16

            Repeater {
                model: Presets.presets

                Tile {
                    id: presetTile

                    required property var modelData
                    // The wallpaper's scheme shows the one in use only while it's in use
                    readonly property var scheme: modelData.colours === "wallpaper" ? (ShellSettings.colourSource === "wallpaper" ? ColourScheme.current : null) : ColourScheme.palettes[modelData.colours]

                    width: 150
                    height: 84
                    label: modelData.label
                    selected: Presets.isCurrent(modelData)
                    onClicked: Presets.apply(modelData)

                    // Background with the text and accent on it, and four of the terminal's colours
                    Rectangle {
                        width: parent.width
                        height: 38
                        radius: 6
                        color: presetTile.scheme?.background ?? Theme.surface
                        border.width: 1
                        border.color: Theme.surface

                        PanelText {
                            visible: !presetTile.scheme
                            anchors.centerIn: parent
                            text: "\u{F0E09}"
                            dim: true
                        }

                        Row {
                            visible: !!presetTile.scheme
                            anchors.centerIn: parent
                            spacing: 5

                            Repeater {
                                model: presetTile.scheme ? [presetTile.scheme.foreground, presetTile.scheme.accent, ...[2, 3, 4, 5].map(i => presetTile.scheme.colors[i])] : []

                                Rectangle {
                                    required property string modelData
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: modelData
                                }
                            }
                        }
                    }
                }
            }
        }

        ToggleRow {
            setting: "presetCursors"
            label: "Change the cursor too"
            description: "Presets pick a cursor that suits them. Off, the cursor stays as it is."
        }
    }

    SettingsGroup {
        title: "Style"

        AppearanceChoice {
            key: "dark"
            label: "Mode"
            description: "Also switches the themes below to their dark or light version, where they have one."
            choices: [true, false]
            current: Appearance.dark
            format: dark => dark ? "Dark" : "Light"
            onChosen: dark => Appearance.setDark(dark)
        }

        ListPicker {
            key: "gtkTheme"
            label: "GTK apps"
            description: "Theme for GTK apps (Firefox, file choosers, most of the desktop)."
            choices: Appearance.gtkThemes
            current: Appearance.gtkTheme
            onPicked: value => Appearance.setGtkTheme(value)
        }

        ListPicker {
            key: "kvantumTheme"
            label: "Qt apps"
            description: "Kvantum theme for Qt apps. They pick it up when next opened."
            choices: Appearance.kvantumThemes
            current: Appearance.kvantumTheme
            placeholder: "Kvantum's default"
            onPicked: value => Appearance.setKvantumTheme(value)
        }
    }

    SettingsGroup {
        title: "Icons and cursor"

        GalleryPicker {
            key: "iconTheme"
            label: "Icons"
            choices: Appearance.iconThemes
            current: Appearance.iconTheme
            pictures: name => Appearance.iconPreviews[name] ?? []
            onPicked: value => Appearance.setIconTheme(value)
        }

        // Each on a dark and a light background, as a cursor has to show up on both
        GalleryPicker {
            key: "cursor"
            label: "Cursor"
            description: "The arrow, text beam and hand, on dark and light."
            choices: Appearance.cursorThemes
            current: Appearance.cursorTheme
            cursors: true
            format: name => name.replace("-cursors", "")
            pictures: name => {
                const previews = Appearance.cursorPreviews[name] ?? {};
                return ["pointer", "text", "hand"].filter(role => previews[role]).map(role => previews[role]);
            }
            onPicked: value => Appearance.setCursor(value, Appearance.cursorSize)
        }

        AppearanceChoice {
            key: "cursorSize"
            label: "Cursor size"
            choices: [24, 32, 40, 48]
            current: Appearance.cursorSize
            onChosen: size => Appearance.setCursor(Appearance.cursorTheme, size)
        }
    }

    SettingsGroup {
        title: "Fonts"

        ListPicker {
            key: "font"
            label: "Interface"
            choices: Appearance.fonts
            current: Appearance.font
            onPicked: value => Appearance.setFont(value, Appearance.fontSize)
        }

        AppearanceChoice {
            key: "fontSize"
            sub: true
            label: "Size"
            choices: [9, 10, 11, 12, 13, 14]
            current: Appearance.fontSize
            onChosen: size => Appearance.setFont(Appearance.font, size)
        }

        ListPicker {
            key: "monoFont"
            label: "Monospace"
            description: "For terminals and code."
            choices: Appearance.monoFonts
            current: Appearance.monoFont
            onPicked: value => Appearance.setMonoFont(value, Appearance.monoSize)
        }

        AppearanceChoice {
            key: "monoSize"
            sub: true
            label: "Size"
            choices: [9, 10, 11, 12, 13, 14]
            current: Appearance.monoSize
            onChosen: size => Appearance.setMonoFont(Appearance.monoFont, size)
        }

        // Qt sizes fonts differently, so it can have its own: the rows below show while it does,
        // and the ↺ is then on the font's row rather than here
        ToggleRow {
            label: "Qt apps use the interface font"
            changed: Appearance.qtFont === "" && Appearance.changed("qtFont")
            onReset: Appearance.revert("qtFont")
            description: Appearance.qtFont === "" ? "Off gives them their own, as Qt sizes fonts a little differently." : `Their own for now: ${Appearance.qtFont} ${Appearance.qtFontSize}.`
            checked: Appearance.qtFont === ""
            onToggled: on => Appearance.setQtFont(on ? "" : Appearance.font, Appearance.fontSize)
        }

        ListPicker {
            visible: Appearance.qtFont !== ""
            key: "qtFont"
            sub: true
            label: "Qt font"
            choices: Appearance.fonts
            current: Appearance.qtFont
            onPicked: value => Appearance.setQtFont(value, Appearance.qtFontSize)
        }

        AppearanceChoice {
            visible: Appearance.qtFont !== ""
            key: "qtFontSize"
            sub: true
            label: "Qt font size"
            choices: [9, 10, 11, 12, 13, 14]
            current: Appearance.qtFontSize
            onChosen: size => Appearance.setQtFont(Appearance.qtFont, size)
        }
    }

    SettingsGroup {
        title: "Colours"

        ListPicker {
            label: "Colour scheme"
            changed: !ShellSettings.isDefault("colourSource")
            onReset: ShellSettings.reset("colourSource")
            description: "Used by the shell, kitty, window borders and the lock and login screens. From the wallpaper, it changes with it."
            choices: ColourScheme.sources
            current: ShellSettings.colourSource
            format: source => ColourScheme.label(source)
            onPicked: source => ShellSettings.colourSource = source
        }

        // The scheme: background, text, accent, then the terminal's colours; spaced from the
        // divider above like a row's text
        Row {
            x: 16
            spacing: 6
            topPadding: 14
            bottomPadding: 16

            Repeater {
                model: ColourScheme.current ? [ColourScheme.current.background, ColourScheme.current.foreground, ColourScheme.current.accent, ...ColourScheme.current.colors.slice(1, 7)] : []

                Rectangle {
                    required property string modelData

                    width: 28
                    height: 28
                    radius: 14
                    color: modelData
                    border.width: 1
                    border.color: Theme.surface
                }
            }
        }
    }

    SettingsGroup {
        title: "More"

        ToggleRow {
            label: "Desktop file chooser in Qt apps"
            changed: Appearance.changed("portalDialogs")
            onReset: Appearance.revert("portalDialogs")
            description: "Qt apps open files with the same dark chooser as everything else, rather than Qt's own. Apps pick it up when next opened."
            checked: Appearance.portalDialogs
            onToggled: on => Appearance.setPortalDialogs(on)
        }

        SettingRow {
            label: "Wallpaper"

            PanelButton {
                icon: "\u{F0E09}"
                label: "Choose…"
                onClicked: Exec.run("qs ipc call launcher wallpaper")
            }
        }
    }

    SettingsGroup {
        title: "Lock and login screens"

        SettingRow {
            id: faceRow
            label: "Picture"
            description: LockShare.shared ? "Pictures from ~/Pictures/profile-pictures. The wallpaper and colours follow too." : "Pictures from ~/Pictures/profile-pictures. The login screen follows once setup has run."
            expandable: true
            expanded: PanelState.isOpen("settings", "faces")
            onExpandToggled: {
                PanelState.toggle("settings", "faces");
                LockShare.refresh();
            }

            Avatar {
                path: LockShare.face
                size: 40
            }
        }

        Flow {
            visible: faceRow.expanded
            x: 16
            width: parent.width - 32
            spacing: 12
            bottomPadding: 16

            Repeater {
                model: LockShare.faces

                Avatar {
                    required property string modelData

                    path: modelData
                    size: 72
                    selected: modelData === LockShare.face
                    clickable: true
                    onClicked: LockShare.setFace(modelData)
                }
            }

            PanelText {
                visible: LockShare.faces.length === 0
                text: "No pictures there yet."
                dim: true
            }
        }

        SettingRow {
            label: "Preview"
            description: "The lock screen in a window, without locking."

            PanelButton {
                icon: "\u{F033E}"
                label: "Preview"
                onClicked: Exec.run("qs ipc call lock preview")
            }
        }
    }

    // A round picture, ringed in the accent colour when it's the one in use
    component Avatar: Item {
        id: avatar

        property string path
        property int size: 40
        property bool selected: false
        property bool clickable: false
        signal clicked

        width: size
        height: size

        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: avatar.selected ? Theme.accent : mouse.containsMouse ? Theme.subtext : "transparent"
        }

        ClippingRectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.surface

            Image {
                anchors.fill: parent
                source: avatar.path !== "" ? `file://${avatar.path}` : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: avatar.size * 2
                sourceSize.height: avatar.size * 2
                asynchronous: true
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: avatar.clickable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: avatar.clicked()
        }
    }

    // A ChoiceRow for one of Appearance's settings (`key`, see Appearance.originals): ↺ once
    // it's been changed here puts back what it was before
    component AppearanceChoice: ChoiceRow {
        property string key

        changed: Appearance.changed(key)
        onReset: Appearance.revert(key)
    }

    // A setting picked from a list that opens below the row, with a search box for long lists.
    // With `key`, ↺ is the Appearance setting's (like AppearanceChoice); otherwise the owner sets
    // `changed` and handles `reset`.
    component ListPicker: DropdownRow {
        id: picker

        property string key: ""
        property var choices: []
        property string current
        property string placeholder: "Default"
        // How a choice shows
        property var format: choice => choice
        signal picked(string value)

        buttonLabel: current !== "" ? format(current) : placeholder
        stateKey: `appearance:${label}`
        searchable: choices.length > 15
        items: (query === "" ? choices : choices.filter(c => picker.format(c).toLowerCase().includes(query)))
            .slice(0, 200)
            .map(choice => ({ label: picker.format(choice), selected: choice === picker.current, value: choice }))
        changed: key !== "" && Appearance.changed(key)
        onReset: {
            if (key !== "")
                Appearance.revert(key);
        }
        onChosen: item => picker.picked(item.value)
    }

    // Like ListPicker for an Appearance setting (`key`), but the choices open as tiles with
    // pictures of each (`pictures` gives a choice's image files); the current one's pictures
    // also show beside the button. `cursors` shows each picture on a dark and a light background.
    component GalleryPicker: Column {
        id: gallery

        property string key
        property string label
        property string description: ""
        property var choices: []
        property string current
        property var pictures: name => []
        property bool cursors: false
        // How a choice's name shows
        property var format: name => name
        signal picked(string value)

        // Open or not kept like DropdownRow's (it comes back after a restart)
        readonly property string stateKey: `picker:appearance:${label}`
        readonly property bool open: PanelState.isOpen("settings", stateKey)

        width: parent.width

        SettingRow {
            label: gallery.label
            description: gallery.description
            changed: Appearance.changed(gallery.key)
            onReset: Appearance.revert(gallery.key)

            Row {
                spacing: 12

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Repeater {
                        model: gallery.pictures(gallery.current).slice(0, gallery.cursors ? 3 : 4)

                        Image {
                            required property string modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            sourceSize.width: 44
                            sourceSize.height: 44
                            fillMode: Image.PreserveAspectFit
                            source: `file://${modelData}`
                            asynchronous: true
                        }
                    }
                }

                PickerButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 240
                    label: gallery.current ? gallery.format(gallery.current) : "Default"
                    open: gallery.open
                    onClicked: PanelState.toggle("settings", gallery.stateKey)
                }
            }
        }

        Flow {
            visible: gallery.open
            x: 16
            width: parent.width - 32
            spacing: 10
            bottomPadding: 16

            Repeater {
                model: gallery.open ? gallery.choices : []

                Tile {
                    id: galleryTile

                    required property string modelData
                    readonly property var shown: gallery.pictures(modelData)

                    width: 200
                    height: 96
                    label: gallery.format(modelData)
                    selected: modelData === gallery.current
                    onClicked: gallery.picked(modelData)

                    // Icons in a row; cursors twice, on dark then light
                    Column {
                        width: parent.width

                        Repeater {
                            model: gallery.cursors ? ["#1e1e1e", "#f2f2f2"] : [""]

                            Rectangle {
                                required property string modelData

                                width: parent.width
                                height: gallery.cursors ? 25 : 50
                                radius: gallery.cursors ? 0 : 6
                                color: modelData === "" ? "transparent" : modelData

                                Row {
                                    anchors.centerIn: parent
                                    spacing: gallery.cursors ? 22 : 6

                                    Repeater {
                                        model: galleryTile.shown

                                        Image {
                                            required property string modelData
                                            width: gallery.cursors ? 22 : 28
                                            height: width
                                            sourceSize.width: width * 2
                                            sourceSize.height: height * 2
                                            fillMode: Image.PreserveAspectFit
                                            source: `file://${modelData}`
                                            asynchronous: true
                                        }
                                    }
                                }
                            }
                        }

                        PanelText {
                            visible: galleryTile.shown.length === 0
                            text: Object.keys(gallery.cursors ? Appearance.cursorPreviews : Appearance.iconPreviews).length === 0 ? "Loading…" : "No preview"
                            dim: true
                        }
                    }
                }
            }
        }
    }

    // A choice shown as a tile: a picture (whatever is put inside) over its name, ringed and
    // ticked while it's the one in use
    component Tile: Rectangle {
        id: tile

        property string label
        property bool selected: false
        default property alias picture: pictureArea.data
        signal clicked

        radius: Theme.radius
        color: tileMouse.containsMouse ? Theme.surfaceHover : Theme.surface
        border.width: selected ? 2 : 0
        border.color: Theme.accent

        Item {
            id: pictureArea
            x: 10
            y: 10
            width: parent.width - 20
        }

        PanelText {
            x: 10
            y: parent.height - 28
            width: parent.width - 20
            elide: Text.ElideRight
            text: (tile.selected ? "\u{F012C} " : "") + tile.label
            color: tile.selected ? Theme.accent : Theme.text
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }
}
