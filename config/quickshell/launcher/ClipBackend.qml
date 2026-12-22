// ~/.config/quickshell/launcher/ClipBackend.qml
// Cliphist reader with on-demand image thumbnail and full-text decoding.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property var entries: []     // [{ id, raw, text, fullText, isImage, contentKind, format, dims, meta, ext }]
    property bool loading: false
    readonly property string thumbDir: "/tmp/qs-clip-thumbs"
    property var _thumbQueue: []
    property var _thumbMap: ({})
    property int thumbRev: 0

    property var _textQueue: []
    property var _textMap: ({})
    property int textRev: 0

    function refresh() {
        if (listProc.running) return;
        root.loading = true;
        listProc.running = true;
    }

    function thumbFor(id) {
        void root.thumbRev;
        return root._thumbMap[id] || "";
    }

    function fullTextFor(id) {
        void root.textRev;
        return root._textMap[id] !== undefined ? root._textMap[id] : "";
    }

    function hasFullText(id) {
        void root.textRev;
        return root._textMap[id] !== undefined;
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

    function ensureFullText(entry) {
        if (!entry || entry.isImage) return;
        if (root._textMap[entry.id] !== undefined) return;
        for (let i = 0; i < root._textQueue.length; i++) {
            if (root._textQueue[i].id === entry.id) return;
        }
        // Keep queue small and prioritize latest selection
        if (root._textQueue.length > 6) root._textQueue.shift();
        root._textQueue.push(entry);
        _drainTextQueue();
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

    function _drainTextQueue() {
        if (textProc.running || root._textQueue.length === 0) return;
        const item = root._textQueue.pop();
        textProc._curId = item.id;
        textProc.command = [
            "sh", "-c",
            "cliphist decode \"$1\" 2>/dev/null | head -c 16384",
            "sh", String(item.id)
        ];
        textProc.running = true;
    }

    function _classifyText(clean) {
        if (/^https?:\/\/\S+$/i.test(clean)) return "url";
        if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(clean)) return "color";
        if (/((^|\s)~\/|(^|\s)\/[a-zA-Z0-9._-]+\/|\b(function|const|let|var|import|export|sudo|git|hyprctl|curl|python3|bash|sh|nmcli|sysctl)\b|=>|\{\s*\})/.test(clean))
            return "code";
        return "text";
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
                    let format = "";
                    let dims = "";
                    let sizePart = "";
                    if (binMatch) {
                        const info = binMatch[1].trim();
                        const fmt = info.match(/\b(png|jpg|jpeg|webp|bmp|gif)\b/i);
                        if (fmt) {
                            isImage = true;
                            ext = fmt[1].toLowerCase() === "jpeg" ? "jpg" : fmt[1].toLowerCase();
                            format = fmt[1].toUpperCase();
                            const dimM = info.match(/\b(\d+x\d+)\b/i);
                            const szM = info.match(/\b([\d.]+\s*[KMG]?i?B)\b/i);
                            dims = dimM ? dimM[1].replace(/x/i, "×") : "";
                            sizePart = szM ? szM[1] : "";
                        }
                    }
                    const cleanText = body.replace(/\s+/g, " ").trim();
                    const contentKind = isImage ? "image" : root._classifyText(cleanText);
                    const imgTitle = dims ? (format + " · " + dims) : ("Image (" + format + ")");
                    const imgMeta = [format, dims, sizePart].filter(Boolean).join(" · ");
                    const kindLabel = contentKind === "url" ? "Link"
                        : (contentKind === "color" ? "Color"
                        : (contentKind === "code" ? "Snippet" : "Text"));
                    const entry = {
                        id: id,
                        raw: raw,
                        text: isImage ? imgTitle : cleanText,
                        fullText: body,
                        isImage: isImage,
                        contentKind: contentKind,
                        format: format,
                        dims: dims,
                        sizePart: sizePart,
                        meta: isImage ? imgMeta : (kindLabel + " · " + cleanText.length + " chars"),
                        ext: ext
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
        id: textProc
        property string _curId: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root._textMap);
                next[textProc._curId] = text;
                root._textMap = next;
                root.textRev++;
            }
        }
        onExited: root._drainTextQueue()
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
            root._textMap = ({});
            root.thumbRev++;
            root.textRev++;
            root.refresh();
        }
    }
}
