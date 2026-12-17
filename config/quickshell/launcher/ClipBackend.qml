// ~/.config/quickshell/launcher/ClipBackend.qml
// Cliphist reader with on-demand image thumbnail decoding.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property var entries: []     // [{ id, raw, text, isImage, mime, dims, thumbPath }]
    property bool loading: false
    readonly property string thumbDir: "/tmp/qs-clip-thumbs"
    property var _thumbQueue: []
    property var _thumbMap: ({})
    property int thumbRev: 0

    function refresh() {
        if (listProc.running) return;
        root.loading = true;
        listProc.running = true;
    }

    function thumbFor(id) {
        void root.thumbRev;
        return root._thumbMap[id] || "";
    }

    function ensureThumb(entry) {
        if (!entry || !entry.isImage) return;
        if (root._thumbMap[entry.id]) return;
        for (let i = 0; i < root._thumbQueue.length; i++) {
            if (root._thumbQueue[i].id === entry.id) return;
        }
        root._thumbQueue.push(entry);
        _drainQueue();
    }

    function _drainQueue() {
        if (thumbProc.running || root._thumbQueue.length === 0) return;
        const item = root._thumbQueue.shift();
        const ext = item.ext || "png";
        const out = root.thumbDir + "/" + item.id + "." + ext;
        thumbProc._curId = item.id;
        thumbProc._curOut = out;
        thumbProc.command = [
            "sh", "-c",
            "mkdir -p \"$1\" && ([ -s \"$3\" ] || cliphist decode \"$2\" > \"$3\") && echo ok",
            "sh", root.thumbDir, String(item.id), out
        ];
        thumbProc.running = true;
    }

    function copyEntry(id) {
        Quickshell.execDetached([
            "sh", "-c",
            "cliphist decode \"$1\" | wl-copy",
            "sh", String(id)
        ]);
    }

    function deleteEntry(rawLine) {
        delProc.command = [
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete",
            "sh", String(rawLine)
        ];
        delProc.running = true;
    }

    function wipeAll() {
        wipeProc.running = true;
    }

    Process {
        id: listProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                const lines = text.split("\n");
                const out = [];
                const limit = Math.min(lines.length, 250);
                for (let i = 0; i < limit; i++) {
                    const raw = lines[i];
                    if (!raw) continue;
                    const tab = raw.indexOf("\t");
                    if (tab <= 0) continue;
                    const id = raw.slice(0, tab).trim();
                    const body = raw.slice(tab + 1);
                    const binMatch = body.match(/^\[\[\s*binary data\s+([^\]]+)\]\]$/i);
                    let isImage = false;
                    let ext = "png";
                    let dims = "";
                    if (binMatch) {
                        const info = binMatch[1];
                        const fmt = info.match(/\b(png|jpg|jpeg|webp|bmp|gif)\b/i);
                        if (fmt) {
                            isImage = true;
                            ext = fmt[1].toLowerCase() === "jpeg" ? "jpg" : fmt[1].toLowerCase();
                            dims = info.trim();
                        }
                    }
                    const entry = {
                        id: id,
                        raw: raw,
                        text: isImage ? ("IMAGE  " + dims) : body.replace(/\s+/g, " ").trim(),
                        fullText: body,
                        isImage: isImage,
                        ext: ext,
                        dims: dims
                    };
                    out.push(entry);
                }
                root.entries = out;
                // Pre-decode up to first 12 image thumbnails
                let queued = 0;
                for (let j = 0; j < out.length && queued < 12; j++) {
                    if (out[j].isImage) {
                        root.ensureThumb(out[j]);
                        queued++;
                    }
                }
            }
        }
        onExited: root.loading = false
    }

    Process {
        id: thumbProc
        property string _curId: ""
        property string _curOut: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "ok") {
                    const next = Object.assign({}, root._thumbMap);
                    next[thumbProc._curId] = "file://" + thumbProc._curOut;
                    root._thumbMap = next;
                    root.thumbRev++;
                }
            }
        }
        onExited: root._drainQueue()
    }

    Process {
        id: delProc
        onExited: root.refresh()
    }

    Process {
        id: wipeProc
        command: ["sh", "-c", "cliphist wipe"]
        onExited: {
            root._thumbMap = ({});
            root.thumbRev++;
            root.refresh();
        }
    }
}
