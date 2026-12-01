import QtQuick
import Quickshell
import Quickshell.Io

// A network device's live details from nmcli, re-read every few seconds while `active`:
// `info` (NetworkConnections.parseShow of its addresses, gateway, DNS and MAC address) and, with
// `wifi`, `radio` for the network it's connected to ({ signal, band, rate, security }, {} when
// none)
Scope {
    id: root

    property string device
    property bool wifi: false
    property bool active: true
    property var info: ({})
    property var radio: ({})

    Timer {
        interval: 4000
        running: root.active && root.device !== ""
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            deviceShow.running = true;
            if (root.wifi)
                wifiList.running = true;
        }
    }

    Process {
        id: deviceShow
        command: ["nmcli", "-t", "-f", "GENERAL.HWADDR,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS", "device", "show", root.device]
        stdout: StdioCollector {
            onStreamFinished: root.info = NetworkConnections.parseShow(text)
        }
    }

    // The connected network's line from the scan list (marked "*")
    Process {
        id: wifiList
        command: ["nmcli", "-t", "-f", "IN-USE,SIGNAL,CHAN,FREQ,RATE,SECURITY", "device", "wifi", "list", "ifname", root.device, "--rescan", "no"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.split("\n").find(l => l.startsWith("*"));
                if (!line) {
                    root.radio = {};
                    return;
                }
                const [, signal, channel, frequency, rate, security] = NetworkConnections.splitFields(line);
                const mhz = parseInt(frequency);
                root.radio = {
                    signal: `${signal}%`,
                    band: `${mhz >= 5900 ? "6" : mhz >= 4900 ? "5" : "2.4"} GHz · channel ${channel}`,
                    rate: rate,
                    security: security || "Open"
                };
            }
        }
    }
}
