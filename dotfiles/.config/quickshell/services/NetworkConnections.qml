pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// NetworkManager's saved connections through nmcli, for Settings › Network: what Quickshell's
// Networking API doesn't cover (networks out of range, IP and DNS settings, hidden networks).
// Actions run one at a time; a failure's message is kept in `error` for the page to show. Also
// what the page and the connectivity panel share about the Wi-Fi networks in range: the devices,
// scanning, connecting, and what a failed connection does.
Singleton {
    id: root

    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wiredDevice: Networking.devices.values.find(d => d.type === DeviceType.Wired) ?? null

    // [{ uuid, name, type ("802-11-wireless", "802-3-ethernet"…), autoconnect, active,
    //    device, lastUsed (ms, 0 if never) }]
    property var connections: []
    // Wi-Fi connections' network names (SSIDs), by uuid: a connection's name can differ (e.g.
    // "Home", or "MyWifi 1" for a second profile). Read once per connection.
    property var ssids: ({})
    // The last action's error, "" if it worked
    property string error: ""

    function refresh(): void {
        list.read();
    }

    // Wi-Fi scanning, for whatever wants it while it's open (the network page, the
    // connectivity panel): [{ holder, device }]. A device scans while anything wants it to, so
    // one closing doesn't stop the other's scan.
    property var scanners: []

    function setScanning(holder: var, device: var): void {
        const before = scanners.find(s => s.holder === holder)?.device ?? null;
        scanners = [...scanners.filter(s => s.holder !== holder), ...(device ? [{ holder: holder, device: device }] : [])];
        if (before && before !== device && !scanners.some(s => s.device === before))
            before.scannerEnabled = false;
        if (device)
            device.scannerEnabled = true;
    }

    // Connects to a network in range when it needs no password (open, or saved), and gives the
    // network whose password field should show: this one if it needs a password, none if its
    // field was showing already (clicking it again hides the field), `asking` unchanged if it's
    // connected
    function connectTo(network: var, asking: var): var {
        if (network.connected)
            return asking;
        if (asking === network)
            return null;
        if (network.known || network.security === WifiSecurityType.Open) {
            network.connect();
            return null;
        }
        return network;
    }

    // A network in range that couldn't connect: true when its password was rejected or is
    // missing, for asking again; any other reason is kept in `error`
    function failed(network: var, reason: int): bool {
        if (reason === ConnectionFailReason.NoSecrets)
            return true;
        error = `Couldn't connect to ${network.name}: ${ConnectionFailReason.toString(reason)}`;
        return false;
    }

    function byUuid(uuid: string): var {
        return connections.find(c => c.uuid === uuid) ?? null;
    }

    // The network a Wi-Fi connection is for (its name until read)
    function ssidOf(connection: var): string {
        return ssids[connection.uuid] || connection.name;
    }

    // nmcli's terse output separates fields with ":" and escapes ":" and "\" inside them
    function splitFields(line: string): var {
        const fields = [];
        let field = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) {
                field += line[++i];
            } else if (c === ":") {
                fields.push(field);
                field = "";
            } else {
                field += c;
            }
        }
        fields.push(field);
        return fields;
    }

    // "key:value" lines (nmcli -t -f … connection/device show) to { key: value }; repeated
    // keys like IP4.DNS[1], IP4.DNS[2] become one list under IP4.DNS
    function parseShow(text: string): var {
        const result = {};
        for (const line of text.split("\n")) {
            if (line === "")
                continue;
            const [key, ...rest] = splitFields(line);
            const value = rest.join(":");
            const base = key.replace(/\[\d+\]$/, "");
            if (base !== key)
                result[base] = [...(result[base] ?? []), value];
            else
                result[key] = value;
        }
        return result;
    }

    // Runs `nmcli <args>` after any action before it, then re-reads the connections. `options`:
    // { quiet (its failure isn't reported, e.g. taking down a connection that may not be up),
    // input (written to its stdin, for secrets), onFail (called if it fails), onSuccess (called
    // with its output if it works), followUp (a later step of the same change, which leaves an
    // earlier step's error shown) }
    function nmcli(args: var, options: var): void {
        const step = Object.assign({ quiet: false, input: "", onFail: null, onSuccess: null, followUp: false }, options);
        actions.enqueue({
            command: ["nmcli", ...args],
            input: step.input,
            started: () => {
                if (!step.quiet && !step.followUp)
                    root.error = "";
            },
            done: (code, stdout, stderr) => {
                if (code !== 0 && !step.quiet)
                    root.error = stderr.trim().replace(/^Error: /, "") || `nmcli failed (${code})`;
                if (code !== 0 && step.onFail)
                    step.onFail();
                if (code === 0 && step.onSuccess)
                    step.onSuccess(stdout);
                root.refresh();
            }
        });
    }

    function setAutoconnect(uuid: string, on: bool): void {
        nmcli(["connection", "modify", uuid, "connection.autoconnect", on ? "yes" : "no"]);
    }

    function connect(uuid: string): void {
        nmcli(["connection", "up", uuid]);
    }

    function disconnect(uuid: string): void {
        nmcli(["connection", "down", uuid]);
    }

    function forget(uuid: string): void {
        nmcli(["connection", "delete", uuid]);
    }

    // changes: { address?: { manual, address ("192.168.1.50/24"), gateway }, dns?: { custom,
    // servers (list) } }; only the parts given are changed, so anything else set on the
    // connection stays. Reconnects an active connection so the change takes effect, unless it
    // couldn't be made.
    function setIpv4(uuid: string, changes: var, active: bool): void {
        const args = ["connection", "modify", uuid];
        if (changes.address?.manual)
            args.push("ipv4.method", "manual", "ipv4.addresses", changes.address.address, "ipv4.gateway", changes.address.gateway);
        else if (changes.address)
            args.push("ipv4.method", "auto", "ipv4.addresses", "", "ipv4.gateway", "");
        if (changes.dns?.custom)
            args.push("ipv4.dns", changes.dns.servers.join(" "), "ipv4.ignore-auto-dns", "yes");
        else if (changes.dns)
            args.push("ipv4.dns", "", "ipv4.ignore-auto-dns", "no");
        if (args.length === 3)
            return;
        // Not changed: don't reconnect (queued right behind)
        nmcli(args, { onFail: active ? () => actions.dropNext() : null });
        if (active)
            nmcli(["connection", "up", uuid], { followUp: true });
    }

    // A WireGuard .conf, named after the file (which must make a valid interface name, up to
    // 15 characters). NetworkManager would start it straight away and on every login, so it's
    // left off with auto-connect off, for you to turn on. The new profile is found by the uuid
    // the import prints ("Connection 'wg0' (<uuid>) successfully added."), as an older one can
    // have the same name.
    function importWireguard(path: string): void {
        const file = path.replace(/^~(?=\/|$)/, Exec.home);
        nmcli(["connection", "import", "type", "wireguard", "file", file], {
            onSuccess: output => {
                const uuid = output.match(/\(([0-9a-f-]{36})\)/)?.[1];
                if (!uuid) {
                    root.error = "Imported, but couldn't find the new connection to turn off";
                    return;
                }
                root.nmcli(["connection", "modify", uuid, "connection.autoconnect", "no"], { followUp: true });
                root.nmcli(["connection", "down", uuid], { quiet: true });
            }
        });
    }

    // A profile for the network, then brought up with the password on nmcli's stdin (on its
    // command line any user could read it); removed again if it doesn't connect
    function connectHidden(ssid: string, password: string): void {
        const uuid = "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, c => {
            const r = Math.floor(Math.random() * 16);
            return (c === "x" ? r : (r & 3) | 8).toString(16);
        });
        const args = ["connection", "add", "type", "wifi", "con-name", ssid, "ssid", ssid, "connection.uuid", uuid, "802-11-wireless.hidden", "yes"];
        if (password !== "")
            args.push("wifi-sec.key-mgmt", "wpa-psk");
        // Not added: don't try to connect it (queued right behind)
        nmcli(args, { onFail: () => actions.dropNext() });
        nmcli(["connection", "up", uuid, ...(password !== "" ? ["passwd-file", "/dev/stdin"] : [])], {
            followUp: true,
            input: password !== "" ? `802-11-wireless-security.psk:${password}\n` : "",
            onFail: () => root.nmcli(["connection", "delete", uuid], { quiet: true })
        });
    }

    Component.onCompleted: refresh()

    ReadProcess {
        id: list
        command: ["nmcli", "-t", "-f", "UUID,NAME,TYPE,AUTOCONNECT,ACTIVE,DEVICE,TIMESTAMP", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.connections = text.split("\n").filter(line => line !== "").map(line => {
                    const [uuid, name, type, autoconnect, active, device, timestamp] = root.splitFields(line);
                    return {
                        uuid: uuid,
                        name: name,
                        type: type,
                        autoconnect: autoconnect === "yes",
                        active: active === "yes",
                        device: device,
                        lastUsed: Number(timestamp) * 1000
                    };
                });
                const unread = root.connections.filter(c => c.type === "802-11-wireless" && root.ssids[c.uuid] === undefined).map(c => c.uuid);
                if (unread.length > 0 && !ssidQuery.running) {
                    ssidQuery.command = ["sh", "-c", 'for uuid; do printf "%s\\t%s\\n" "$uuid" "$(nmcli -g 802-11-wireless.ssid connection show "$uuid")"; done', "sh", ...unread];
                    ssidQuery.running = true;
                }
            }
        }
    }

    // "uuid<TAB>ssid" per connection; -g escapes ":" and "\" like the terse output
    Process {
        id: ssidQuery
        stdout: StdioCollector {
            onStreamFinished: {
                const updated = Object.assign({}, root.ssids);
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab > 0)
                        updated[line.slice(0, tab)] = line.slice(tab + 1).replace(/\\(.)/g, "$1");
                }
                root.ssids = updated;
            }
        }
    }

    // One at a time, in order; a secret (`input`) goes on nmcli's stdin
    ProcessQueue {
        id: actions
    }
}
