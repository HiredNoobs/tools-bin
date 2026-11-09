import QtQuick
import qs
import qs.components
import qs.services

// Opens the system panel (wired up in Bar.qml). Doubles as the battery warning, as the
// battery lives in that panel: amber when it's low and red when it's critical (Battery.warning).
BarText {
    text: "\u{F08C7}"
    leftPadding: 15
    restingColour: ({ low: Theme.warning, critical: Theme.critical })[Battery.warning] ?? Theme.text
}
