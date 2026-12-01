import QtQuick
import qs
import qs.components
import qs.services

// Settings › Displays: the screens' layout (drag them into place; they snap edge to edge), each
// screen's resolution, refresh rate, scale, rotation, adaptive sync and mirroring, saving the
// layout for login, brightness (the laptop's backlight and DDC monitors) and nightlight with an
// optional schedule. Changes that could blank a screen ask to be kept (bar/DisplayConfirm, on every
// screen) and undo themselves after 15 seconds (Monitors.guard).
Column {
    id: root

    readonly property var monitors: Monitors.monitors

    function displayName(monitor: var): string {
        return Monitors.isBuiltIn(monitor.name) ? "Built-in display" : monitor.model || monitor.name;
    }

    // "1920x1080@59.98" -> [width, height, rate]
    function splitMode(mode: string): var {
        const [size, rate] = mode.split("@");
        const [width, height] = size.split("x").map(Number);
        return [width, height, Number(rate)];
    }

    function formatRate(rate: real): string {
        return `${Math.round(rate * 100) / 100} Hz`;
    }

    // Where a dragged screen lands: touching the nearest side of another screen, lined up with
    // its top or bottom when close, keeping some overlap along that side
    function snap(monitor: var, x: real, y: real): var {
        const others = Monitors.enabledMonitors.filter(m => m.name !== monitor.name && m.mirrorOf === "");
        const w = monitor.logicalWidth;
        const h = monitor.logicalHeight;
        const near = 60;
        // Where the dragged screen (`size` long, wanting to start at `v`) goes along another's
        // side (from `start`, `length` long): overlapping it by at least `near`, and flush with
        // either end when within `near` of it
        const align = (v, size, start, length) => {
            const clamped = Math.max(start - size + near, Math.min(start + length - near, v));
            if (Math.abs(clamped - start) < near)
                return start;
            if (Math.abs(clamped + size - (start + length)) < near)
                return start + length - size;
            return clamped;
        };
        let best = null;
        for (const o of others) {
            const besideY = align(y, h, o.y, o.logicalHeight);
            const besideX = align(x, w, o.x, o.logicalWidth);
            const candidates = [
                [o.x + o.logicalWidth, besideY],
                [o.x - w, besideY],
                [besideX, o.y + o.logicalHeight],
                [besideX, o.y - h]
            ];
            for (const [cx, cy] of candidates) {
                const distance = Math.hypot(cx - x, cy - y);
                if (!best || distance < best.distance)
                    best = { x: cx, y: cy, distance: distance };
            }
        }
        return best ? [Math.round(best.x), Math.round(best.y)] : [Math.round(x), Math.round(y)];
    }

    spacing: 24

    // An error from earlier in the session isn't shown again
    Component.onCompleted: Monitors.lastError = ""

    Banner {
        text: Monitors.lastError
        closable: true
        onClosed: Monitors.lastError = ""
    }

    // The layout: screens drawn to scale, dragged into place
    SettingsGroup {
        visible: Monitors.enabledMonitors.length > 1
        title: "Layout"

        Item {
            id: canvas

            // Mirrored screens sit on another, so aren't drawn
            readonly property var shown: Monitors.enabledMonitors.filter(m => m.mirrorOf === "")
            readonly property real minX: Math.min(...shown.map(m => m.x))
            readonly property real minY: Math.min(...shown.map(m => m.y))
            readonly property real maxX: Math.max(...shown.map(m => m.x + m.logicalWidth))
            readonly property real maxY: Math.max(...shown.map(m => m.y + m.logicalHeight))
            // Room around the screens to drag into
            readonly property real factor: Math.min((width - 120) / (maxX - minX), (height - 80) / (maxY - minY))
            readonly property real offsetX: (width - (maxX - minX) * factor) / 2
            readonly property real offsetY: (height - (maxY - minY) * factor) / 2

            width: parent.width
            height: 240

            PanelText {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Drag a screen to move it; it snaps to the others' edges."
                dim: true
                font.pixelSize: Theme.panelFontSize - 2
            }

            Repeater {
                model: canvas.shown

                Rectangle {
                    id: screen

                    required property var modelData
                    readonly property real homeX: canvas.offsetX + (modelData.x - canvas.minX) * canvas.factor
                    readonly property real homeY: canvas.offsetY + (modelData.y - canvas.minY) * canvas.factor - 12

                    x: homeX
                    y: homeY
                    width: modelData.logicalWidth * canvas.factor
                    height: modelData.logicalHeight * canvas.factor
                    radius: 6
                    color: dragArea.containsMouse || dragArea.drag.active ? Theme.surfaceHover : Qt.alpha(Theme.text, 0.12)
                    border.width: 2
                    border.color: dragArea.drag.active ? Theme.accent : Qt.alpha(Theme.text, 0.25)
                    z: dragArea.drag.active ? 1 : 0

                    Column {
                        anchors.centerIn: parent
                        spacing: 2

                        PanelText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.displayName(screen.modelData)
                        }

                        PanelText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: screen.modelData.name
                            dim: true
                            font.pixelSize: Theme.panelFontSize - 2
                        }
                    }

                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: dragArea.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        drag.target: screen
                        drag.threshold: 4

                        onReleased: {
                            if (Math.abs(screen.x - screen.homeX) < 1 && Math.abs(screen.y - screen.homeY) < 1)
                                return;
                            const x = (screen.x - canvas.offsetX) / canvas.factor + canvas.minX;
                            const y = (screen.y + 12 - canvas.offsetY) / canvas.factor + canvas.minY;
                            const [snappedX, snappedY] = root.snap(screen.modelData, x, y);
                            // Back to its binding until the new layout is read
                            screen.x = Qt.binding(() => screen.homeX);
                            screen.y = Qt.binding(() => screen.homeY);
                            if (snappedX !== screen.modelData.x || snappedY !== screen.modelData.y)
                                Monitors.setPosition(screen.modelData.name, snappedX, snappedY);
                        }
                    }
                }
            }
        }

        ChoiceRow {
            label: "Main display"
            description: "Has workspaces 1-10 (Super+number) and the games workspace."
            // ↺ only while the saved main is here to go back to
            changed: choices.includes(Monitors.savedMain) && current !== Monitors.savedMain
            onReset: Monitors.setMain(Monitors.savedMain)
            choices: canvas.shown.map(m => m.name)
            current: WorkspaceRanges.main
            format: name => root.displayName(Monitors.byName(name))
            onChosen: name => Monitors.setMain(name)
        }
    }

    Repeater {
        model: root.monitors

        SettingsGroup {
            id: monitorGroup

            required property var modelData
            readonly property var monitor: modelData
            // Its scale and rotation in the saved layout, which their ↺ go back to. Without a saved
            // layout there's no ↺, as the default rule's isn't read.
            readonly property var saved: Monitors.savedSpecs[monitor.name] ?? null
            readonly property var size: root.splitMode(monitor.mode)
            readonly property string resolution: `${size[0]}x${size[1]}`
            // Resolutions largest first, and the refresh rates of the current one
            readonly property var resolutions: [...new Set(monitor.modes.map(mode => mode.split("@")[0]))]
                .sort((a, b) => {
                    const [aw, ah] = a.split("x").map(Number);
                    const [bw, bh] = b.split("x").map(Number);
                    return bw * bh - aw * ah;
                })
            readonly property var rates: ratesAt(resolution)
            readonly property var others: Monitors.monitors.filter(m => m.name !== monitor.name && !m.disabled)

            // A resolution's modes, fastest first
            function ratesAt(resolution: string): var {
                return monitor.modes.filter(mode => mode.startsWith(`${resolution}@`))
                    .sort((a, b) => root.splitMode(b)[2] - root.splitMode(a)[2]);
            }

            title: `${root.displayName(monitor)}  ·  ${monitor.name}`

            ToggleRow {
                label: "On"
                description: !monitorGroup.monitor.disabled && Monitors.enabledMonitors.length <= 1 ? "The only screen on, so it can't be turned off." : ""
                checked: !monitorGroup.monitor.disabled
                onToggled: on => Monitors.setEnabled(monitorGroup.monitor.name, on)
            }

            DropdownRow {
                visible: !monitorGroup.monitor.disabled
                label: "Resolution"
                changed: monitorGroup.monitor.mode !== monitorGroup.monitor.modes[0]
                onReset: Monitors.setMode(monitorGroup.monitor.name, monitorGroup.monitor.modes[0])
                buttonWidth: 0
                buttonLabel: monitorGroup.resolution.replace("x", " × ")
                stateKey: `resolution:${monitorGroup.monitor.name}`
                // The best refresh rate at each resolution
                items: monitorGroup.resolutions.map(resolution => ({
                            label: resolution.replace("x", " × "),
                            selected: resolution === monitorGroup.resolution,
                            mode: monitorGroup.ratesAt(resolution)[0]
                        }))
                onChosen: item => Monitors.setMode(monitorGroup.monitor.name, item.mode)
            }

            ChoiceRow {
                visible: !monitorGroup.monitor.disabled && monitorGroup.rates.length > 1
                label: "Refresh rate"
                choices: monitorGroup.rates
                current: monitorGroup.rates.find(mode => Math.abs(root.splitMode(mode)[2] - monitorGroup.size[2]) < 0.05)
                format: mode => root.formatRate(root.splitMode(mode)[2])
                onChosen: mode => Monitors.setMode(monitorGroup.monitor.name, mode)
            }

            ChoiceRow {
                visible: !monitorGroup.monitor.disabled
                label: "Scale"
                description: "Makes everything bigger; the screen then has less room."
                changed: monitorGroup.saved?.scale !== undefined && Math.abs(monitorGroup.monitor.scale - monitorGroup.saved.scale) > 0.01
                onReset: Monitors.setScale(monitorGroup.monitor.name, monitorGroup.saved.scale)
                choices: Monitors.allScales
                current: Monitors.allScales.find(scale => Math.abs(scale - monitorGroup.monitor.scale) < 0.01)
                format: scale => `${scale}×`
                onChosen: scale => Monitors.setScale(monitorGroup.monitor.name, scale)
            }

            ChoiceRow {
                visible: !monitorGroup.monitor.disabled
                label: "Rotation"
                changed: monitorGroup.saved?.transform !== undefined && monitorGroup.monitor.transform !== monitorGroup.saved.transform
                onReset: Monitors.setTransform(monitorGroup.monitor.name, monitorGroup.saved.transform)
                choices: [0, 1, 2, 3]
                current: monitorGroup.monitor.transform % 4
                format: transform => ["Normal", "90°", "180°", "270°"][transform]
                onChosen: transform => Monitors.setTransform(monitorGroup.monitor.name, transform)
            }

            ToggleRow {
                visible: !monitorGroup.monitor.disabled
                label: "Adaptive sync"
                description: "Lets the screen match games' frame rate (VRR / FreeSync), if it supports it."
                changed: monitorGroup.monitor.vrr
                onReset: Monitors.setVrr(monitorGroup.monitor.name, false)
                checked: monitorGroup.monitor.vrr
                onToggled: on => Monitors.setVrr(monitorGroup.monitor.name, on)
            }

            ChoiceRow {
                visible: !monitorGroup.monitor.disabled && monitorGroup.others.length > 0
                label: "Mirror"
                description: "Show the same picture as another screen."
                changed: monitorGroup.monitor.mirrorOf !== ""
                onReset: Monitors.setMirror(monitorGroup.monitor.name, "")
                choices: ["", ...monitorGroup.others.map(m => m.name)]
                current: monitorGroup.monitor.mirrorOf
                format: name => name === "" ? "Off" : name
                onChosen: name => Monitors.setMirror(monitorGroup.monitor.name, name)
            }
        }
    }

    SettingsGroup {
        title: "At login"

        SettingRow {
            label: Monitors.hasSaved ? "Using a saved layout" : "Using the default layout"
            description: Monitors.hasSaved ? "Saved from here or the display panel. Changes since aren't kept unless saved again." : "Save to keep this layout after logging out or restarting."

            Row {
                spacing: 8

                PanelButton {
                    visible: Monitors.hasSaved
                    label: "Use defaults"
                    onClicked: Monitors.resetSaved()
                }

                PanelButton {
                    label: "Save this layout"
                    highlighted: true
                    enabled: !Monitors.confirming
                    onClicked: Monitors.save()
                }
            }
        }
    }

    SettingsGroup {
        visible: Brightness.available || ExternalBrightness.available
        title: "Brightness"

        BrightnessSlider {
            visible: Brightness.available
            label: "Built-in display"
            value: Brightness.fraction
            from: Brightness.minFraction
            onCommitted: value => Brightness.set(value)
        }

        // External monitors, over DDC (ExternalBrightness)
        Repeater {
            model: ExternalBrightness.displays

            BrightnessSlider {
                required property var modelData

                label: modelData.name
                description: "Over DDC/CI, which is slow, so the monitor can lag a little behind the slider."
                value: ExternalBrightness.level(modelData.name)
                onCommitted: value => ExternalBrightness.set(modelData.name, value)
            }
        }
    }

    SettingsGroup {
        title: "Nightlight"

        ToggleRow {
            label: "Nightlight"
            description: "Warmer colours, easier on the eyes at night."
            checked: Nightlight.enabled
            onToggled: on => Nightlight.setEnabled(on)
        }

        // Right is warmer (Nightlight.warmth), the temperature shown in the description
        SliderRow {
            changed: !ShellSettings.isDefault("nightlightTemperature")
            onReset: ShellSettings.reset("nightlightTemperature")
            label: "Warmth"
            description: `${ShellSettings.nightlightTemperature} K`
            value: Nightlight.warmth
            sliderWidth: 260
            valueWidth: 0
            onCommitted: value => Nightlight.setWarmth(value)
        }

        ToggleRow {
            setting: "nightlightSchedule"
            label: "On a schedule"
            description: "Switching it by hand still works, until the next start or end."
        }

        SettingRow {
            changed: !ShellSettings.isDefault("nightlightEnd") || !ShellSettings.isDefault("nightlightStart")
            onReset: {
                ShellSettings.reset("nightlightEnd");
                ShellSettings.reset("nightlightStart");
            }
            visible: ShellSettings.nightlightSchedule
            sub: true
            label: "From"

            Row {
                spacing: 8

                TimeField {
                    value: ShellSettings.nightlightStart
                    onCommitted: value => ShellSettings.nightlightStart = value
                }

                PanelText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "to"
                    dim: true
                }

                TimeField {
                    value: ShellSettings.nightlightEnd
                    onCommitted: value => ShellSettings.nightlightEnd = value
                }
            }
        }
    }

    // A screen's brightness, 0 to 1, shown as a percentage
    component BrightnessSlider: SliderRow {
        sliderWidth: 260
        valueWidth: 40
        format: value => `${Math.round(value * 100)}%`
    }

    // "HH:MM", saved when valid and Enter is pressed or it loses focus ("9:05" saved as "09:05");
    // left with something that isn't a time, it goes back to the saved one
    component TimeField: CommitField {
        width: 80
        placeholder: "HH:MM"
        commitOnLeave: true
        acceptable: text => /^([01]?\d|2[0-3]):[0-5]\d$/.test(text)
        normalize: text => text.padStart(5, "0")
        valid: acceptable(text.trim())
    }
}
