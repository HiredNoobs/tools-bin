import QtQuick
import Quickshell.Io

// A Process that reads something: `read()` asked for while it's running reads again once it's
// done, rather than being dropped, so what it last read is never older than the last change.
Process {
    id: root

    property bool again: false

    function read(): void {
        if (running)
            again = true;
        else
            running = true;
    }

    // Streams finish, then it exits, then it stops running: what it read has been handled
    onRunningChanged: {
        if (!running && again) {
            again = false;
            Qt.callLater(() => root.running = true);
        }
    }
}
