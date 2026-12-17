// ~/.config/quickshell/icons/LucidAppIcons.qml
// Port of lucid's Gravity tonal vector app icon engine, dynamically recolored
// in CIE LAB space from Theme.qml's active palette (wallpaper / preset accent).
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Singleton {
    id: root

    property var slots: ({})
    property var apps: ({})
    property var kinds: []
    property bool loaded: false
    property int paletteVersion: 0
    property var _cache: ({})

    // Extra local aliases for custom scratchpads / Ubuntu desktop ids
    readonly property var localAliases: ({
        "kitty-scratch": "app-terminal",
        "org.gnome.texteditor": "app-editor",
        "gnome-text-editor": "app-editor",
        "hyprland settings": "app-lucid-settings",
        "settings": "app-lucid-settings",
        "preferences-system": "app-lucid-settings"
    })

    readonly property color cPrimary: Theme.accentSolid
    readonly property color cSecondary: Theme.accent2
    readonly property color cTertiary: Theme.ok
    readonly property color cError: Theme.danger
    readonly property color cNeutral: Theme.text
    readonly property color cContainer: Theme.bgCard

    onCPrimaryChanged: _invalidate()
    onCSecondaryChanged: _invalidate()
    onCTertiaryChanged: _invalidate()
    onCErrorChanged: _invalidate()
    onCNeutralChanged: _invalidate()
    onCContainerChanged: _invalidate()

    function _invalidate() {
        root._cache = ({});
        root.paletteVersion = root.paletteVersion + 1;
    }

    function _baseFor(fam) {
        switch (fam) {
        case "primary":   return root.cPrimary;
        case "secondary": return root.cSecondary;
        case "tertiary":  return root.cTertiary;
        case "error":     return root.cError;
        case "container": return root.cContainer;
        default:          return root.cNeutral;
        }
    }

    function has(slot) {
        return slot !== "" && root.slots[slot] !== undefined;
    }

    function parts(slot) {
        if (!slot || slot === "") return [];
        return root.slots[slot] || [];
    }

    function _keys(s) {
        if (!s) return [];
        s = String(s).toLowerCase().trim();
        if (s === "") return [];
        const out = [s];
        const slash = s.lastIndexOf("/");
        if (slash >= 0) {
            s = s.slice(slash + 1);
            out.push(s);
        }
        const bare = s.replace(/\.(desktop|svg|png|xpm)$/, "");
        if (bare !== s) {
            s = bare;
            out.push(s);
        }
        const dot = s.lastIndexOf(".");
        if (dot > 0 && dot < s.length - 1)
            out.push(s.slice(dot + 1));
        const tail = s.replace(/[-_](bin|browser|desktop|client|app|stable|beta|nightly|git|scratch)$/, "");
        if (tail !== s)
            out.push(tail);
        return out;
    }

    function appSlot(id, wmClass, iconName, name, cats) {
        if (!root.loaded) return "";
        const tries = [].concat(_keys(id), _keys(wmClass), _keys(iconName), _keys(name));
        for (let i = 0; i < tries.length; i++) {
            const k = tries[i];
            const aliasHit = root.localAliases[k];
            if (aliasHit && root.slots[aliasHit]) return aliasHit;
            const hit = root.apps[k];
            if (hit && root.slots[hit]) return hit;
        }
        let c = cats || [];
        if (typeof c === "string") c = c.split(/[;\s]+/);
        for (let j = 0; j < root.kinds.length; j++) {
            if (c.indexOf(root.kinds[j][0]) >= 0 && root.slots[root.kinds[j][1]])
                return root.kinds[j][1];
        }
        return "";
    }

    function slotFor(key, iconName, name) {
        return root.appSlot(key, key, iconName || "", name || "", []);
    }

    // ---- CIE LAB tonal ramp helpers (matches lucid's exact Gravity look) ----
    function _lin(c) {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    function _gam(c) {
        return c <= 0.0031308 ? 12.92 * c : 1.055 * Math.pow(c, 1 / 2.4) - 0.055;
    }

    function _f(t) {
        return t > 216 / 24389 ? Math.cbrt(t) : (24389 / 27 * t + 16) / 116;
    }

    function _fi(t) {
        const t3 = t * t * t;
        return t3 > 216 / 24389 ? t3 : (116 * t - 16) / (24389 / 27);
    }

    function _rgb(L, a, b) {
        const fy = (L + 16) / 116;
        const x = 0.95047 * _fi(fy + a / 500);
        const y = L > 8 ? fy * fy * fy : L / (24389 / 27);
        const z = 1.08883 * _fi(fy - b / 200);
        return [
            3.2404542 * x - 1.5371385 * y - 0.4985314 * z,
            -0.969266 * x + 1.8760108 * y + 0.041556 * z,
            0.0556434 * x - 0.2040259 * y + 1.0572252 * z
        ];
    }

    function _inGamut(v) {
        return v[0] >= -0.0005 && v[0] <= 1.0005
            && v[1] >= -0.0005 && v[1] <= 1.0005
            && v[2] >= -0.0005 && v[2] <= 1.0005;
    }

    function _toneOf(c) {
        const y = 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
        return y <= 216 / 24389 ? y * 24389 / 27 : 116 * Math.cbrt(y) - 16;
    }

    function _atTone(c, t) {
        const r = _lin(c.r), g = _lin(c.g), b = _lin(c.b);
        const x = _f((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047);
        const y = _f(0.2126729 * r + 0.7151522 * g + 0.072175 * b);
        const z = _f((0.0193339 * r + 0.119192 * g + 0.9503041 * b) / 1.08883);
        const A = 500 * (x - y), B = 200 * (y - z);
        let v = _rgb(t, A, B);
        if (!_inGamut(v)) {
            let lo = 0, hi = 1;
            for (let i = 0; i < 14; i++) {
                const mid = (lo + hi) / 2;
                if (_inGamut(_rgb(t, A * mid, B * mid))) lo = mid;
                else hi = mid;
            }
            v = _rgb(t, A * lo, B * lo);
        }
        return Qt.rgba(
            _gam(Math.max(0, Math.min(1, v[0]))),
            _gam(Math.max(0, Math.min(1, v[1]))),
            _gam(Math.max(0, Math.min(1, v[2]))),
            1
        );
    }

    function tone(key) {
        // Read paletteVersion so QML bindings automatically recolor on theme swap
        const ver = root.paletteVersion;
        if (!key || typeof key !== "string") return root.cNeutral;
        const idx = key.lastIndexOf("-");
        if (idx < 0) return root.cNeutral;
        const fam = key.slice(0, idx);
        const t = Number(key.slice(idx + 1));
        const id = ver + ":" + fam + ":" + t;
        const hit = root._cache[id];
        if (hit !== undefined) return hit;

        const isDark = _toneOf(root.cContainer) < 50;
        let c;
        if (fam === "container" && isDark) {
            const raised = _atTone(root.cPrimary, Math.max(18, Math.min(26, _toneOf(root.cContainer) + 10)));
            // Subtle accent-tinted dark tile plate matching dark desktop surfaces
            const tileBase = Qt.rgba(
                root.cContainer.r * 0.78 + raised.r * 0.22,
                root.cContainer.g * 0.78 + raised.g * 0.22,
                root.cContainer.b * 0.78 + raised.b * 0.22,
                1
            );
            c = t === 25 ? tileBase : _atTone(tileBase, Math.max(4, _toneOf(tileBase) + t - 25));
        } else {
            c = _atTone(_baseFor(fam), t);
        }
        root._cache[id] = c;
        return c;
    }

    FileView {
        id: gravityFile
        path: Qt.resolvedUrl("themes/gravity.json").toString().replace("file://", "")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                const shared = data.paths || {};
                const sl = data.slots || {};
                for (const s in sl) {
                    const arr = sl[s];
                    for (let i = 0; i < arr.length; i++) {
                        if (arr[i].ref !== undefined)
                            arr[i].d = shared[arr[i].ref] || "";
                    }
                }
                root.slots = sl;
                root.apps = data.apps || {};
                root.kinds = data.kinds || [];
                root.loaded = true;
            } catch (e) {
                console.warn("LucidAppIcons: failed to parse gravity.json:", e);
            }
        }
    }
}
