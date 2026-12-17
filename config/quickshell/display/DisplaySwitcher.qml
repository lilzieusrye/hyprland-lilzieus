// ~/.config/quickshell/display/DisplaySwitcher.qml
// Fast, native Quickshell display mode switcher (SUPER + P).
// Matches Google Sans Flex + LucidIcon aesthetic with visual monitor diagrams,
// instant 1-4 hotkeys, arrow-key grid navigation, active badge, and zero-lag IPC.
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

    readonly property var modes: [
        {
            id: "laptop",
            key: "1",
            title: "Chỉ laptop",
            desc: root.laptopName + (root.laptopMode !== "" ? "  ·  " + root.laptopMode : ""),
            needsExternal: false
        },
        {
            id: "extend",
            key: "2",
            title: "Mở rộng (2 màn)",
            desc: root.externalConnected
                ? (root.laptopName + "  +  " + root.externalName)
                : "Chưa cắm màn hình ngoài",
            needsExternal: true
        },
        {
            id: "mirror",
            key: "3",
            title: "Nhân bản (Mirror)",
            desc: root.externalConnected
                ? "Hiển thị giống nhau trên cả 2 màn"
                : "Chưa cắm màn hình ngoài",
            needsExternal: true
        },
        {
            id: "external",
            key: "4",
            title: "Chỉ màn ngoài",
            desc: root.externalConnected
                ? (root.externalName + (root.externalMode !== "" ? "  ·  " + root.externalMode : ""))
                : "Chưa cắm màn hình ngoài",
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

    function moveSelection(dx, dy) {
        // 2x2 grid navigation: col = idx % 2, row = Math.floor(idx / 2)
        let col = root.selectedIdx % 2;
        let row = Math.floor(root.selectedIdx / 2);
        if (dx !== 0) col = (col + dx + 2) % 2;
        if (dy !== 0) row = (row + dy + 2) % 2;
        const next = row * 2 + col;
        if (root.modeEnabled(next)) {
            root.selectedIdx = next;
            return;
        }
        // Fallback linear scan for next enabled mode
        const step = (dx + dy) >= 0 ? 1 : -1;
        for (let k = 1; k <= 4; k++) {
            const cand = (root.selectedIdx + k * step + 4) % 4;
            if (root.modeEnabled(cand)) {
                root.selectedIdx = cand;
                return;
            }
        }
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

    // Keep cached status fresh on startup & hotplug so opening SUPER+P is instant with zero flash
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

    // ---- Custom crisp vector mini-monitor diagrams for each mode ----
    component ModeGlyph: Item {
        id: mg
        property string modeId: "laptop"
        property bool highlighted: false
        property bool activeMode: false

        readonly property color screenFill: highlighted || activeMode
            ? Theme.alpha(Theme.accentSolid, 0.24)
            : Theme.alpha(Theme.text, 0.07)
        readonly property color screenBorder: highlighted || activeMode
            ? Theme.accentSolid
            : Theme.alpha(Theme.text, 0.55)
        readonly property color mutedBorder: Theme.alpha(Theme.text, 0.25)

        width: 58
        height: 44

        // 1. Laptop only
        Item {
            visible: mg.modeId === "laptop"
            anchors.centerIn: parent
            width: 44
            height: 30

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 1
                width: 34
                height: 22
                radius: 3.5
                color: mg.screenFill
                border.width: 1.6
                border.color: mg.screenBorder

                Rectangle {
                    anchors.centerIn: parent
                    width: 12
                    height: 3
                    radius: 1.5
                    color: mg.screenBorder
                    opacity: 0.85
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 25
                width: 44
                height: 3.5
                radius: 1.8
                color: mg.screenBorder
            }
        }

        // 2. Extend (two side-by-side screens)
        Item {
            visible: mg.modeId === "extend"
            anchors.centerIn: parent
            width: 54
            height: 30

            // Left laptop screen
            Rectangle {
                x: 0
                y: 5
                width: 22
                height: 16
                radius: 3
                color: mg.screenFill
                border.width: 1.5
                border.color: mg.screenBorder
            }
            Rectangle {
                x: -2
                y: 23
                width: 26
                height: 2.5
                radius: 1.2
                color: mg.screenBorder
            }

            // Right external display
            Rectangle {
                x: 27
                y: 1
                width: 27
                height: 20
                radius: 3
                color: mg.screenFill
                border.width: 1.6
                border.color: mg.screenBorder
            }
            Rectangle {
                x: 37
                y: 21
                width: 7
                height: 3.5
                color: mg.screenBorder
            }
            Rectangle {
                x: 33
                y: 24.5
                width: 15
                height: 2.5
                radius: 1.2
                color: mg.screenBorder
            }
        }

        // 3. Mirror (overlapping synced screens)
        Item {
            visible: mg.modeId === "mirror"
            anchors.centerIn: parent
            width: 48
            height: 32

            // Back screen
            Rectangle {
                x: 14
                y: 1
                width: 30
                height: 21
                radius: 3.5
                color: Theme.alpha(mg.screenBorder, 0.1)
                border.width: 1.4
                border.color: Theme.alpha(mg.screenBorder, 0.55)
            }
            // Front screen
            Rectangle {
                x: 4
                y: 8
                width: 30
                height: 21
                radius: 3.5
                color: Theme._bgBase
                border.width: 1.6
                border.color: mg.screenBorder

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1.5
                    radius: 2
                    color: mg.screenFill
                }
                // Synced "=" mark
                Column {
                    anchors.centerIn: parent
                    spacing: 3
                    Rectangle { width: 11; height: 2; radius: 1; color: mg.screenBorder }
                    Rectangle { width: 11; height: 2; radius: 1; color: mg.screenBorder }
                }
            }
        }

        // 4. External only
        Item {
            visible: mg.modeId === "external"
            anchors.centerIn: parent
            width: 44
            height: 32

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 1
                width: 40
                height: 24
                radius: 3.5
                color: mg.screenFill
                border.width: 1.6
                border.color: mg.screenBorder

                Rectangle {
                    anchors.centerIn: parent
                    width: 14
                    height: 3
                    radius: 1.5
                    color: mg.screenBorder
                    opacity: 0.85
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 25
                width: 7
                height: 4
                color: mg.screenBorder
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 29
                width: 20
                height: 2.8
                radius: 1.4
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

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Soft backdrop — click outside to dismiss
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.44 : 0.0)
                Behavior on color { ColorAnimation { duration: 160 } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closeOverlay()
                }
            }

            // Keyboard focus container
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
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                        root.moveSelection(-1, 0);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                        root.moveSelection(1, 0);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                        root.moveSelection(0, -1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                        root.moveSelection(0, 1);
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

            // Main Floating Card
            Rectangle {
                id: card
                width: Math.min(680, parent.width - 48)
                height: cardCol.implicitHeight + 36
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.open ? 0 : 12
                radius: 16
                color: Theme.alpha(Theme._bgBase, 0.94)
                border.width: 1
                border.color: Theme.alpha(Theme.accentSolid, 0.48)
                opacity: root.open ? 1.0 : 0.0
                scale: root.open ? 1.0 : 0.94

                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Absorb clicks inside card
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 16

                    // ---- Header ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Theme.alpha(Theme.accentSolid, 0.14)
                            border.width: 1
                            border.color: Theme.alpha(Theme.accentSolid, 0.35)

                            LucidIcon {
                                anchors.centerIn: parent
                                name: "monitor"
                                fill: 1
                                size: 19
                                color: Theme.accentSolid
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: "CHỌN CHẾ ĐỘ MÀN HÌNH"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                                font.letterSpacing: 0.4
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                text: root.externalConnected
                                    ? (root.laptopName + " (Laptop)  ·  " + root.externalName + " (" + root.externalDesc + ")")
                                    : (root.laptopName + " (Laptop)  ·  Chưa kết nối màn ngoài")
                            }
                        }

                        // Quick link to full Display Settings
                        Rectangle {
                            Layout.preferredHeight: 28
                            Layout.preferredWidth: settingsRow.implicitWidth + 18
                            radius: 8
                            color: settingsMa.containsMouse ? Theme.alpha(Theme.accentSolid, 0.16) : Theme.alpha(Theme.text, 0.05)
                            border.width: 1
                            border.color: settingsMa.containsMouse ? Theme.accentSolid : Theme.border
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Row {
                                id: settingsRow
                                anchors.centerIn: parent
                                spacing: 5
                                LucidIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "tune"
                                    size: 13
                                    color: settingsMa.containsMouse ? Theme.accentSolid : Theme.textDim
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Cài đặt"
                                    color: settingsMa.containsMouse ? Theme.accentSolid : Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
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

                        // Close button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: closeMa.containsMouse ? Theme.alpha(Theme.danger, 0.2) : "transparent"
                            border.width: 1
                            border.color: closeMa.containsMouse ? Theme.alpha(Theme.danger, 0.5) : "transparent"

                            LucidIcon {
                                anchors.centerIn: parent
                                name: "close"
                                size: 16
                                color: closeMa.containsMouse ? Theme.danger : Theme.textDim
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

                    // Hairline divider
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.border
                    }

                    // ---- 2x2 Visual Mode Grid ----
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 12
                        rowSpacing: 12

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
                                Layout.preferredHeight: 106
                                radius: 12
                                opacity: enabledCard ? 1.0 : 0.36
                                color: hot
                                    ? Theme.alpha(Theme.accentSolid, 0.14)
                                    : (isActive ? Theme.alpha(Theme.accentSolid, 0.08) : Theme.bgCard)
                                border.width: (hot || isActive) ? 1.5 : 1
                                border.color: hot
                                    ? Theme.accentSolid
                                    : (isActive ? Theme.alpha(Theme.accentSolid, 0.55) : Theme.border)

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                // Top-right pills: Active indicator + Keycap [1..4]
                                Row {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 6

                                    Rectangle {
                                        visible: modeCard.isActive
                                        height: 18
                                        width: activeLbl.implicitWidth + 14
                                        radius: 9
                                        color: Theme.alpha(Theme.accentSolid, 0.22)
                                        border.width: 1
                                        border.color: Theme.alpha(Theme.accentSolid, 0.55)

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 4
                                            Rectangle {
                                                width: 5; height: 5; radius: 3
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.accentSolid
                                            }
                                            Text {
                                                id: activeLbl
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "ĐANG DÙNG"
                                                color: Theme.accentSolid
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                font.bold: true
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: 20
                                        height: 18
                                        radius: 5
                                        color: modeCard.hot
                                            ? Theme.alpha(Theme.accentSolid, 0.24)
                                            : Theme.alpha(Theme.text, 0.07)
                                        border.width: 1
                                        border.color: modeCard.hot
                                            ? Theme.alpha(Theme.accentSolid, 0.5)
                                            : Theme.border

                                        Text {
                                            anchors.centerIn: parent
                                            text: modeCard.modelData.key
                                            color: modeCard.hot ? Theme.accentSolid : Theme.textDim
                                            font.family: Theme.monoFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                    }
                                }

                                // Card body: Vector Diagram + Title/Description
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 14
                                    anchors.topMargin: 18
                                    anchors.bottomMargin: 12
                                    spacing: 14

                                    Rectangle {
                                        Layout.preferredWidth: 66
                                        Layout.preferredHeight: 54
                                        radius: 10
                                        color: modeCard.hot || modeCard.isActive
                                            ? Theme.alpha(Theme.accentSolid, 0.1)
                                            : Theme.alpha(Theme.text, 0.04)
                                        border.width: 1
                                        border.color: modeCard.hot || modeCard.isActive
                                            ? Theme.alpha(Theme.accentSolid, 0.28)
                                            : Theme.border

                                        ModeGlyph {
                                            anchors.centerIn: parent
                                            modeId: modeCard.modelData.id
                                            highlighted: modeCard.hot
                                            activeMode: modeCard.isActive
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: modeCard.modelData.title
                                            color: modeCard.hot || modeCard.isActive ? Theme.text : Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 14
                                            font.bold: true
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: modeCard.modelData.desc
                                            color: modeCard.hot ? Theme.text : Theme.textDim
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

                    // ---- Footer bar ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: root.switching ? Theme.accentSolid : Theme.textFaint
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: root.switching
                            text: root.switching
                                ? ("Đang chuyển sang " + root.switchingLabel + "…")
                                : "Phím 1–4 chọn nhanh  ·  Mũi tên di chuyển  ·  Enter áp dụng  ·  Esc đóng"
                        }

                        Row {
                            spacing: 6
                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.externalConnected ? Theme.ok : Theme.textFaint
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                text: root.externalConnected ? "2 màn hình sẵn sàng" : "1 màn hình"
                            }
                        }
                    }
                }
            }
        }
    }
}
