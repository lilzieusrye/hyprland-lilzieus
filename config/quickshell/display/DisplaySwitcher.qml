// ~/.config/quickshell/display/DisplaySwitcher.qml
// Minimal, modern horizontal visual display mode switcher (SUPER + P).
// Instant 1-4 hotkeys, arrow/Tab navigation, crisp vector monitor previews, zero-lag IPC.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../icons"

Scope {
    id: root

    property bool open: false
    property bool mounted: false
    property bool switching: false
    property string switchingLabel: ""
    property int selectedIdx: 0
    property var targetScreen: Quickshell.screens[0]

    // Live monitor info populated by `display-menu status`
    property string laptopName: "eDP-1"
    property bool laptopConnected: true
    property bool laptopActive: false
    property string laptopMode: ""
    property string laptopDesc: "Màn hình tích hợp"

    property string externalName: "HDMI-A-1"
    property bool externalConnected: false
    property bool externalActive: false
    property string externalMode: ""
    property string externalDesc: "Màn hình ngoài"

    property string currentMode: "laptop"

    readonly property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/display-menu"

    // Cohesive corner radius scale matching Launcher
    readonly property int rShell: Theme.radius === 0 ? 0 : Math.min(20, Math.max(14, Math.round(Theme.radius * 0.58)))
    readonly property int rCard:  rShell === 0 ? 0 : 13
    readonly property int rPill:  rShell === 0 ? 0 : 8

    function compactSpec(name, modeStr) {
        if (!modeStr) return name;
        const hzMatch = String(modeStr).match(/(\d+(?:\.\d+)?)\s*Hz\b|@(\d+(?:\.\d+)?)/i);
        if (hzMatch) return name + " · " + Math.round(parseFloat(hzMatch[1] || hzMatch[2])) + "Hz";
        return name + " · " + modeStr;
    }

    readonly property var modes: [
        {
            id: "laptop",
            key: "1",
            title: "Chỉ laptop",
            desc: root.compactSpec(root.laptopName, root.laptopMode),
            needsExternal: false
        },
        {
            id: "extend",
            key: "2",
            title: "Mở rộng",
            desc: root.externalConnected
                ? (root.laptopName + " + " + root.externalName)
                : "Chưa kết nối",
            needsExternal: true
        },
        {
            id: "mirror",
            key: "3",
            title: "Nhân bản",
            desc: root.externalConnected
                ? "Đồng bộ 2 màn"
                : "Chưa kết nối",
            needsExternal: true
        },
        {
            id: "external",
            key: "4",
            title: "Chỉ màn ngoài",
            desc: root.externalConnected
                ? root.compactSpec(root.externalName, root.externalMode)
                : "Chưa kết nối",
            needsExternal: true
        }
    ]

    function pickFocusedScreen() {
        const fm = Hyprland.focusedMonitor;
        if (fm && fm.name) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === fm.name)
                    return Quickshell.screens[i];
            }
        }
        return Quickshell.screens[0];
    }

    function modeEnabled(idx) {
        const m = root.modes[idx];
        if (!m) return false;
        return !m.needsExternal || root.externalConnected;
    }

    function indexOfMode(id) {
        for (let i = 0; i < root.modes.length; i++) {
            if (root.modes[i].id === id) return i;
        }
        return 0;
    }

    function refreshStatus() {
        if (!statusProc.running) statusProc.running = true;
    }

    function openOverlay() {
        unmountTimer.stop();
        root.targetScreen = root.pickFocusedScreen();
        root.switching = false;
        root.switchingLabel = "";
        root.selectedIdx = root.indexOfMode(root.currentMode);
        root.mounted = true;
        root.refreshStatus();
        Qt.callLater(() => { root.open = true; });
    }

    function closeOverlay() {
        root.open = false;
        unmountTimer.restart();
    }

    function toggleOverlay() {
        if (root.open) root.closeOverlay();
        else root.openOverlay();
    }

    function stepSelection(delta) {
        for (let k = 1; k <= 4; k++) {
            const cand = (root.selectedIdx + k * delta + 4) % 4;
            if (root.modeEnabled(cand)) {
                root.selectedIdx = cand;
                return;
            }
        }
    }

    function applyByIndex(idx) {
        if (root.switching || !root.modeEnabled(idx)) return;
        const m = root.modes[idx];
        root.selectedIdx = idx;
        if (m.id === root.currentMode) {
            root.closeOverlay();
            return;
        }
        root.applyMode(m.id, m.title);
    }

    function applyMode(modeId, label) {
        if (root.switching) return;
        root.switching = true;
        root.switchingLabel = label || modeId;
        applyProc.command = [root.scriptPath, modeId];
        applyProc.running = true;
    }

    Timer {
        id: unmountTimer
        interval: 210
        onTriggered: {
            if (!root.open) root.mounted = false;
        }
    }

    Process {
        id: statusProc
        command: [root.scriptPath, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text.trim());
                    root.laptopName = j.laptop || "eDP-1";
                    root.laptopConnected = !!j.laptopConnected;
                    root.laptopActive = !!j.laptopActive;
                    root.laptopMode = j.laptopMode || "";
                    root.laptopDesc = j.laptopDesc || "Màn hình tích hợp";

                    root.externalName = j.external || "HDMI-A-1";
                    root.externalConnected = !!j.externalConnected;
                    root.externalActive = !!j.externalActive;
                    root.externalMode = j.externalMode || "";
                    root.externalDesc = j.externalDesc || root.externalName;

                    root.currentMode = j.currentMode || "laptop";
                    if (!root.switching) {
                        const activeIdx = root.indexOfMode(root.currentMode);
                        if (root.modeEnabled(activeIdx)) root.selectedIdx = activeIdx;
                    }
                } catch (e) {
                    console.warn("DisplaySwitcher: status parse error:", e);
                }
            }
        }
    }

    Process {
        id: applyProc
        onExited: {
            root.switching = false;
            root.switchingLabel = "";
            root.refreshStatus();
            root.closeOverlay();
        }
    }

    Component.onCompleted: root.refreshStatus()

    Timer {
        id: hotplugDebounce
        interval: 450
        onTriggered: root.refreshStatus()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (/^monitor(added|removed)/.test(event.name))
                hotplugDebounce.restart();
        }
    }

    IpcHandler {
        target: "display"
        function toggle(): void { root.toggleOverlay(); }
        function open(): void { root.openOverlay(); }
        function close(): void { root.closeOverlay(); }
        function set(mode: string): void { root.applyMode(mode, mode); }
    }

    // Minimal reusable keycap hint
    component KeyHint: Row {
        property string keys: ""
        property string label: ""
        spacing: 5
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            height: 19
            width: Math.max(20, khTxt.implicitWidth + 10)
            radius: 5
            color: Theme.alpha(Theme.text, 0.065)
            border.width: 1
            border.color: Theme.alpha(Theme.text, 0.08)
            Text {
                id: khTxt
                anchors.centerIn: parent
                text: keys
                color: Theme.textDim
                font.family: Theme.monoFont
                font.pixelSize: 10
                font.bold: true
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: label
            color: Theme.textFaint
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
    }

    // ---- Crisp minimalist vector monitor diagrams ----
    component ModeGlyph: Item {
        id: mg
        property string modeId: "laptop"
        property bool highlighted: false
        property bool activeMode: false

        readonly property bool lit: highlighted || activeMode
        readonly property color screenFill: lit
            ? Theme.alpha(Theme.accentSolid, 0.22)
            : Theme.alpha(Theme.text, 0.055)
        readonly property color screenBorder: lit
            ? Theme.accentSolid
            : Theme.alpha(Theme.text, 0.45)
        readonly property color accentBar: lit
            ? Theme.accentSolid
            : Theme.alpha(Theme.text, 0.28)

        width: 84
        height: 52

        // 1. Laptop only
        Item {
            visible: mg.modeId === "laptop"
            anchors.centerIn: parent
            width: 58
            height: 38

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 2
                width: 46
                height: 29
                radius: 5
                color: mg.screenFill
                border.width: 1.6
                border.color: mg.screenBorder

                // Subtle miniature top bar + window card inside screen
                Rectangle {
                    x: 6; y: 6
                    width: 16; height: 3; radius: 1.5
                    color: mg.accentBar
                }
                Rectangle {
                    x: 6; y: 12
                    width: 34; height: 11; radius: 2.5
                    color: Theme.alpha(mg.accentBar, 0.28)
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 33
                width: 58
                height: 3.5
                radius: 1.8
                color: mg.screenBorder
            }
        }

        // 2. Extend (laptop + external monitor side-by-side)
        Item {
            visible: mg.modeId === "extend"
            anchors.centerIn: parent
            width: 78
            height: 40

            // Left: Laptop
            Rectangle {
                x: 2; y: 10
                width: 28; height: 20
                radius: 4
                color: mg.screenFill
                border.width: 1.5
                border.color: mg.screenBorder

                Rectangle {
                    x: 4; y: 5; width: 12; height: 2.5; radius: 1.2
                    color: mg.accentBar
                }
                Rectangle {
                    x: 4; y: 10; width: 20; height: 6; radius: 2
                    color: Theme.alpha(mg.accentBar, 0.26)
                }
            }
            Rectangle {
                x: 0; y: 32
                width: 32; height: 2.8
                radius: 1.4
                color: mg.screenBorder
            }

            // Right: External Monitor
            Rectangle {
                x: 36; y: 2
                width: 40; height: 28
                radius: 4.5
                color: mg.screenFill
                border.width: 1.6
                border.color: mg.screenBorder

                Rectangle {
                    x: 5; y: 5; width: 15; height: 3; radius: 1.5
                    color: mg.accentBar
                }
                Rectangle {
                    x: 5; y: 11; width: 30; height: 11; radius: 2.5
                    color: Theme.alpha(mg.accentBar, 0.28)
                }
            }
            Rectangle {
                x: 53; y: 30
                width: 6; height: 4.5
                color: mg.screenBorder
            }
            Rectangle {
                x: 46; y: 34.5
                width: 20; height: 2.8
                radius: 1.4
                color: mg.screenBorder
            }
        }

        // 3. Mirror (layered synchronized displays)
        Item {
            visible: mg.modeId === "mirror"
            anchors.centerIn: parent
            width: 64
            height: 42

            // Back screen
            Rectangle {
                x: 20; y: 2
                width: 40; height: 27
                radius: 5
                color: Theme.alpha(mg.screenBorder, 0.08)
                border.width: 1.4
                border.color: Theme.alpha(mg.screenBorder, 0.5)
            }
            // Front screen
            Rectangle {
                x: 4; y: 11
                width: 40; height: 27
                radius: 5
                color: Theme._bgBase
                border.width: 1.6
                border.color: mg.screenBorder

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1.6
                    radius: 3.4
                    color: mg.screenFill
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 3.5
                    Rectangle { width: 14; height: 2.2; radius: 1.1; color: mg.screenBorder }
                    Rectangle { width: 14; height: 2.2; radius: 1.1; color: mg.screenBorder }
                }
            }
        }

        // 4. External monitor only
        Item {
            visible: mg.modeId === "external"
            anchors.centerIn: parent
            width: 58
            height: 42

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 2
                width: 52
                height: 31
                radius: 5
                color: mg.screenFill
                border.width: 1.6
                border.color: mg.screenBorder

                Rectangle {
                    x: 7; y: 6
                    width: 18; height: 3; radius: 1.5
                    color: mg.accentBar
                }
                Rectangle {
                    x: 7; y: 12
                    width: 38; height: 13; radius: 2.5
                    color: Theme.alpha(mg.accentBar, 0.28)
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 33
                width: 7
                height: 5
                color: mg.screenBorder
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 38
                width: 24
                height: 3
                radius: 1.5
                color: mg.screenBorder
            }
        }
    }

    LazyLoader {
        active: root.mounted

        PanelWindow {
            id: overlayWin

            screen: root.targetScreen
            WlrLayershell.namespace: "display-switcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors { top: true; bottom: true; left: true; right: true }

            // Soft backdrop — click outside dismisses
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.38 : 0.0)
                Behavior on color { ColorAnimation { duration: 150 } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closeOverlay()
                }
            }

            // Keyboard focus handler
            Item {
                id: keyHandler
                anchors.fill: parent
                focus: true

                Component.onCompleted: forceActiveFocus()
                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) keyHandler.forceActiveFocus();
                    }
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        root.closeOverlay();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_1) {
                        root.applyByIndex(0);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_2) {
                        root.applyByIndex(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_3) {
                        root.applyByIndex(2);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_4) {
                        root.applyByIndex(3);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                        root.stepSelection(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                        root.stepSelection(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Tab) {
                        root.stepSelection((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Backtab) {
                        root.stepSelection(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.applyByIndex(root.selectedIdx);
                        event.accepted = true;
                    }
                }
            }

            // Main Floating Surface
            Rectangle {
                id: card
                width: Math.min(688, parent.width - 48)
                height: cardCol.implicitHeight
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.open ? -12 : 4
                radius: root.rShell
                color: Theme.alpha(Theme._bgBase, Math.max(0.94, Theme.bgAlpha))
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.13)
                clip: true
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 0.96

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                // Subtle top edge specular highlight
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: root.rShell
                    anchors.rightMargin: root.rShell
                    height: 1
                    color: Theme.alpha(Theme.text, 0.09)
                    z: 2
                }

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 0

                    // ---- Minimal Header ----
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 14
                            spacing: 10

                            LucidIcon {
                                name: "monitor"
                                fill: 1
                                size: 18
                                color: Theme.accentSolid
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Text {
                                text: "Màn hình"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.bold: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            // Quiet connection status chip
                            Rectangle {
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: connRow.implicitWidth + 14
                                radius: 11
                                color: Theme.alpha(Theme.text, 0.055)
                                Layout.alignment: Qt.AlignVCenter

                                Row {
                                    id: connRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: root.externalConnected ? Theme.ok : Theme.textFaint
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.externalConnected
                                            ? (root.laptopName + " · " + root.externalName)
                                            : (root.laptopName + " · 1 màn")
                                        color: Theme.textDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Ghost Settings link
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: settingsRow.implicitWidth + 16
                                radius: root.rPill
                                color: settingsMa.containsMouse ? Theme.alpha(Theme.text, 0.08) : "transparent"
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Row {
                                    id: settingsRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    LucidIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "tune"
                                        size: 14
                                        color: settingsMa.containsMouse ? Theme.text : Theme.textDim
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Cài đặt"
                                        color: settingsMa.containsMouse ? Theme.text : Theme.textDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                    }
                                }

                                MouseArea {
                                    id: settingsMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.closeOverlay();
                                        Quickshell.execDetached(["qs", "ipc", "call", "settings", "display"]);
                                    }
                                }
                            }

                            // Minimal close button
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: root.rPill
                                color: closeMa.containsMouse ? Theme.alpha(Theme.danger, 0.18) : "transparent"
                                Behavior on color { ColorAnimation { duration: 100 } }

                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 16
                                    color: closeMa.containsMouse ? Theme.danger : Theme.textFaint
                                }

                                MouseArea {
                                    id: closeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.closeOverlay()
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Theme.alpha(Theme.text, 0.07)
                        }
                    }

                    // ---- 4-Column Horizontal Visual Mode Strip ----
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 16
                        spacing: 10

                        Repeater {
                            model: root.modes

                            delegate: Rectangle {
                                id: modeCard
                                required property var modelData
                                required property int index

                                readonly property bool enabledCard: !modelData.needsExternal || root.externalConnected
                                readonly property bool isActive: root.currentMode === modelData.id
                                readonly property bool isSelected: root.selectedIdx === index
                                readonly property bool hot: enabledCard && (isSelected || cardMa.containsMouse)

                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 162
                                radius: root.rCard
                                opacity: enabledCard ? 1.0 : 0.34
                                color: hot
                                    ? Theme.alpha(Theme.accentSolid, 0.14)
                                    : (isActive ? Theme.alpha(Theme.accentSolid, 0.07) : Theme.alpha(Theme.bgCard, 0.72))
                                border.width: hot ? 1.5 : 1
                                border.color: hot
                                    ? Theme.accentSolid
                                    : (isActive ? Theme.alpha(Theme.accentSolid, 0.42) : Theme.alpha(Theme.text, 0.07))
                                scale: hot ? 1.015 : 1.0

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                // Top-left subtle keycap [1..4]
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.topMargin: 10
                                    anchors.leftMargin: 10
                                    width: 20
                                    height: 18
                                    radius: 5
                                    color: modeCard.hot
                                        ? Theme.alpha(Theme.accentSolid, 0.22)
                                        : Theme.alpha(Theme.text, 0.065)

                                    Text {
                                        anchors.centerIn: parent
                                        text: modeCard.modelData.key
                                        color: modeCard.hot ? Theme.accentSolid : Theme.textFaint
                                        font.family: Theme.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                // Top-right active checkmark
                                LucidIcon {
                                    visible: modeCard.isActive
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 10
                                    anchors.rightMargin: 10
                                    name: "check_circle"
                                    fill: 1
                                    size: 17
                                    color: Theme.accentSolid
                                }

                                // Vertical centerpiece: Vector diagram + title + spec
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    anchors.topMargin: 32
                                    anchors.bottomMargin: 14
                                    spacing: 8

                                    ModeGlyph {
                                        Layout.alignment: Qt.AlignHCenter
                                        modeId: modeCard.modelData.id
                                        highlighted: modeCard.hot
                                        activeMode: modeCard.isActive
                                    }

                                    Item { Layout.fillHeight: true }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: modeCard.modelData.title
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.bold: true
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: modeCard.modelData.desc
                                            color: modeCard.hot ? Theme.textDim : Theme.textFaint
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                        }
                                    }
                                }

                                MouseArea {
                                    id: cardMa
                                    anchors.fill: parent
                                    hoverEnabled: modeCard.enabledCard
                                    cursorShape: modeCard.enabledCard ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                    onEntered: {
                                        if (modeCard.enabledCard) root.selectedIdx = modeCard.index;
                                    }
                                    onClicked: root.applyByIndex(modeCard.index)
                                }
                            }
                        }
                    }

                    // ---- Minimal Footer Bar ----
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: Theme.alpha(Theme.text, 0.07)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            spacing: 14

                            // Switching state
                            Row {
                                visible: root.switching
                                spacing: 7
                                Layout.fillWidth: true
                                LucidIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "sync"
                                    size: 14
                                    color: Theme.accentSolid
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Đang chuyển sang " + root.switchingLabel + "…"
                                    color: Theme.accentSolid
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            // Normal key hints
                            Row {
                                visible: !root.switching
                                spacing: 14
                                KeyHint { keys: "1–4"; label: "Chọn nhanh" }
                                KeyHint { keys: "←→";  label: "Di chuyển" }
                                KeyHint { keys: "↵";   label: "Áp dụng" }
                                KeyHint { keys: "Esc"; label: "Đóng" }
                            }

                            Item { visible: !root.switching; Layout.fillWidth: true }
                        }
                    }
                }
            }
        }
    }
}
