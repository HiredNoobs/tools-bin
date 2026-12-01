import QtQuick
import Quickshell.Io

// A FileView whose file is deleted and later written again. FileView skips writing text that
// matches what it last read or wrote, even when the file has gone since, so after a delete the
// same text would never be written again. `remove()` deletes the file (a moment later: through
// rm), `deleted()` says something else did, and `write(text)` writes even text it wrote before.
FileView {
    id: root

    // Deleted since it was last read or written
    property bool gone: false

    // Written straight away, so the empty write in `write()` can't land after the real one
    blockWrites: true

    function remove(): void {
        gone = true;
        remover.running = true;
    }

    function deleted(): void {
        gone = true;
    }

    // Once the file has gone, an empty write first makes the text differ from the last
    function write(text: string): void {
        if (gone)
            setText("");
        gone = false;
        setText(text);
    }

    property Process remover: Process {
        command: ["rm", "-f", root.path]
    }
}
