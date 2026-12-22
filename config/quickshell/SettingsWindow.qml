// ~/.config/quickshell/SettingsWindow.qml
// HYPER-DECK // Minimal Sci-Fi Command Console Settings Window.
// Unconventional sidebar-free architecture: slim draggable top bridge,
// full-width 45-degree chamfered HUD viewport, and bottom orbital command deck.
// Zero duplicated navigation, zero redundant telemetry, full IPC compatibility.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "SettingsPages"
import "icons"

Scope {
    id: root

    property bool showing: false
    property int selectedIndex: 0
    property string searchQuery: ""

    readonly property bool isDarkMode: (0.2126 * Theme._bgBase.r + 0.7152 * Theme._bgBase.g + 0.0722 * Theme._bgBase.b) <= 0.5

    Process {
        id: themeToggleProc
        command: ["python3", Quickshell.env("HOME") + "/.config/lilzieus/bin/theme.py", "toggle"]
    }

    readonly property var navItems: [
        // 01-04 VISUAL
        {
            code: "01", group: "VISUAL", key: "appearance", name: "Appearance", shortName: "APPEAR",
            icon: "palette", page: "AppearancePage",
            keywords: "blur gaps border rounding corner animation layout font opacity performance battery shadow speed"
        },
        {
            code: "02", group: "VISUAL", key: "themes", name: "Themes", shortName: "THEMES",
            icon: "style", page: "ThemesPage",
            keywords: "color palette preset matugen dark light profile scheme"
        },
        {
            code: "03", group: "VISUAL", key: "wallpapers", name: "Wallpaper", shortName: "WALLS",
            icon: "wallpaper", page: "WallpaperPage",
            keywords: "wallpaper background live mp4 mpvpaper awww transition rotate timer random battery scaling"
        },
        {
            code: "04", group: "VISUAL", key: "dock", name: "Dock & Wave", shortName: "DOCK",
            icon: "dock_to_bottom", page: "DockPage",
            keywords: "notch bottom pins autohide visualizer cava spectrum audio wave"
        },
        // 05-09 HARDWARE & LINK
        {
            code: "05", group: "I/O LINK", key: "display", name: "Display", shortName: "DISPLAY",
            icon: "monitor", page: "DisplayPage",
            keywords: "screen monitor resolution refresh rate hz scale rotation transform main external hdmi"
        },
        {
            code: "06", group: "I/O LINK", key: "sound", name: "Audio", shortName: "AUDIO",
            icon: "volume_up", page: "AudioPage",
            keywords: "sound volume pipewire output input microphone mic speaker headphones port mute"
        },
        {
            code: "07", group: "I/O LINK", key: "input", name: "Input", shortName: "INPUT",
            icon: "mouse", page: "InputPage",
            keywords: "mouse pointer sensitivity acceleration touchpad natural scroll tap keyboard layout xkb"
        },
        {
            code: "08", group: "I/O LINK", key: "network", name: "Network", shortName: "NET",
            icon: "wifi", page: "NetworkPage",
            keywords: "wifi wireless ethernet lan internet ssid password connection"
        },
        {
            code: "09", group: "I/O LINK", key: "bluetooth", name: "Bluetooth", shortName: "BT",
            icon: "bluetooth", page: "BluetoothPage",
            keywords: "bt pair connect headphones speaker wireless devices"
        },
        // 10-11 CORE
        {
            code: "10", group: "CORE", key: "keybinds", name: "Keybinds", shortName: "KEYS",
            icon: "keyboard_command_key", page: "KeybindsPage",
            keywords: "shortcut hotkey bind custom browser screenshot super key"
        },
        {
            code: "11", group: "CORE", key: "system", name: "System", shortName: "SYSTEM",
            icon: "computer", page: "SystemPage",
            keywords: "cpu gpu ram memory network telemetry uptime os host avatar info privacy lyrics weather ip"
        }
    ]

    function matchesQuery(item) {
        const q = root.searchQuery.trim().toLowerCase()
        if (q === "") return true
        const hay = (item.code + " " + item.name + " " + item.shortName + " " + item.group + " " + item.key + " " + (item.keywords || "")).toLowerCase()
        return hay.indexOf(q) >= 0
    }

    readonly property var matchedIndices: {
        const out = []
        for (let i = 0; i < root.navItems.length; i++) {
            if (root.matchesQuery(root.navItems[i])) out.push(i)
        }
        return out
    }

    readonly property var currentItem: root.navItems[root.selectedIndex] || root.navItems[0]

    function selectModule(idx) {
        if (idx < 0 || idx >= root.navItems.length) return
        const changed = root.selectedIndex !== idx
        root.selectedIndex = idx
        if (changed) scanSweep.restart()
    }

    function openByKey(key) {
        for (let i = 0; i < root.navItems.length; i++) {
            if (root.navItems[i].key === key) {
                root.selectedIndex = i
                break
            }
        }
        root.show()
    }

    function show() {
        root.showing = true
    }

    function hide() {
        root.showing = false
        root.searchQuery = ""
    }

    function toggle() {
        if (root.showing) root.hide()
        else root.show()
    }

    function stepPage(delta) {
        const n = root.navItems.length
        if (n <= 0) return
        root.selectModule((root.selectedIndex + delta + n) % n)
    }

    // Preserve all existing Bar/SidePanel/Keybind IPC targets
    IpcHandler {
        target: "settings"
        function toggle(): void     { root.toggle() }
        function show(): void       { root.show() }
        function hide(): void       { root.hide() }
        function system(): void     { root.openByKey("system") }
        function sound(): void      { root.openByKey("sound") }
        function appearance(): void { root.openByKey("appearance") }
        function themes(): void     { root.openByKey("themes") }
        function wallpapers(): void { root.openByKey("wallpapers") }
        function wallpaper(): void  { root.openByKey("wallpapers") }
        function bar(): void        { root.show() }
        function dock(): void       { root.openByKey("dock") }
        function sidepanel(): void  { root.show() }
        function display(): void    { root.openByKey("display") }
        function input(): void      { root.openByKey("input") }
        function network(): void    { root.openByKey("network") }
        function bluetooth(): void  { root.openByKey("bluetooth") }
        function keybinds(): void   { root.openByKey("keybinds") }
    }

    FloatingWindow {
        id: win

        title: "Hyprland Settings"
        visible: root.showing
        color: Theme.alpha(Theme._bgBase, Math.min(Math.max(0.95, Theme.bgAlpha), 254 / 255))

        implicitWidth: 1160
        implicitHeight: 740
        minimumSize.width: 840
        minimumSize.height: 540

        onClosed: {
            root.showing = false
            root.searchQuery = ""
        }

        onVisibleChanged: {
            if (visible) {
                keyRoot.forceActiveFocus()
                hudGridCanvas.requestPaint()
                scanSweep.restart()
            }
        }

        Shortcut {
            sequence: "Ctrl+F"
            context: Qt.WindowShortcut
            enabled: win.visible
            onActivated: {
                searchInput.forceActiveFocus()
                searchInput.selectAll()
            }
        }

        Item {
            id: keyRoot
            anchors.fill: parent
            focus: true

            Keys.onEscapePressed: {
                if (root.searchQuery !== "") root.searchQuery = ""
                else root.hide()
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                    root.stepPage(-1)
                    event.accepted = true
                } else if (event.key === Qt.Key_Tab) {
                    root.stepPage(1)
                    event.accepted = true
                } else if ((event.modifiers & Qt.AltModifier) && (event.key === Qt.Key_Left || event.key === Qt.Key_Up)) {
                    root.stepPage(-1)
                    event.accepted = true
                } else if ((event.modifiers & Qt.AltModifier) && (event.key === Qt.Key_Right || event.key === Qt.Key_Down)) {
                    root.stepPage(1)
                    event.accepted = true
                }
            }

            // Optional user background image if enabled in Theme
            BackgroundImage {
                id: bgPic
                anchors.fill: parent
                radius: 0
            }

            // Static Architectural Dot-Matrix Backdrop (repaints only on resize or theme change)
            Canvas {
                id: hudGridCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                Connections {
                    target: Theme
                    function onPaletteChanged() { hudGridCanvas.requestPaint() }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    const w = width
                    const h = height
                    ctx.clearRect(0, 0, w, h)
                    if (w < 10 || h < 10) return

                    // 1. Subtle coordinate dot matrix
                    const step = 28
                    ctx.fillStyle = Theme.alpha(Theme.text, root.isDarkMode ? 0.06 : 0.08)
                    for (let y = 20; y < h - 14; y += step) {
                        for (let x = 20; x < w - 14; x += step) {
                            ctx.fillRect(x, y, 1.5, 1.5)
                        }
                    }

                    // 2. Micro diagonal corner hatch ticks
                    ctx.strokeStyle = Theme.alpha(Theme.accentSolid, 0.28)
                    ctx.lineWidth = 1.5
                    ctx.beginPath()
                    for (let i = 0; i < 5; i++) {
                        const ox = w - 26 - i * 7
                        ctx.moveTo(ox, 5)
                        ctx.lineTo(ox - 5, 10)
                    }
                    for (let i = 0; i < 5; i++) {
                        const bx = 26 + i * 7
                        ctx.moveTo(bx, h - 5)
                        ctx.lineTo(bx + 5, h - 10)
                    }
                    ctx.stroke()

                    // 3. Top & bottom center alignment reticle ticks
                    ctx.strokeStyle = Theme.alpha(Theme.accentSolid, 0.35)
                    ctx.lineWidth = 1.5
                    ctx.beginPath()
                    ctx.moveTo(w * 0.5 - 36, 4)
                    ctx.lineTo(w * 0.5 + 36, 4)
                    ctx.moveTo(w * 0.5 - 36, h - 4)
                    ctx.lineTo(w * 0.5 + 36, h - 4)
                    ctx.stroke()
                }
            }

            // =================================================================
            // CLEAN 3-TIER SCI-FI CONSOLE (NO DUPLICATED NAV OR TELEMETRY)
            //   1. Minimal Command Bridge (identity + index + search + polarity + close)
            //   2. Full-Width Asymmetric Chamfered Viewport
            //   3. Single Bottom Orbital Command Deck (10 equal-width tactical pads)
            // =================================================================
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // -------------------------------------------------------------
                // TIER 1: MINIMAL COMMAND BRIDGE (44px)
                // -------------------------------------------------------------
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42

                    // Native drag handle across empty bridge space
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onPressed: win.startSystemMove()
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 10

                        // Left: Chamfered Core Emblem + Deck Name + Compact Sector Index
                        RowLayout {
                            spacing: 10

                            ChamferBox {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                cutTL: 0; cutTR: 7; cutBL: 7; cutBR: 0
                                fillColor: Theme.alpha(Theme.accentSolid, 0.16)
                                strokeColor: Theme.alpha(Theme.accentSolid, 0.65)
                                strokeWidth: 1

                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: "hub"
                                    fill: 1
                                    size: 16
                                    color: Theme.accentSolid
                                }
                            }

                            Text {
                                text: "HYPR//DECK"
                                color: Theme.text
                                font.family: Theme.monoFont
                                font.pixelSize: 13
                                font.bold: true
                                font.letterSpacing: 1.8
                            }

                            Rectangle {
                                width: 5; height: 5
                                rotation: 45
                                color: Theme.ok

                                SequentialAnimation on opacity {
                                    running: win.visible
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 0.35; duration: 1300; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.35; to: 1.0; duration: 1300; easing.type: Easing.InOutSine }
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: idxBadge.implicitWidth + 12
                                radius: 2
                                color: Theme.alpha(Theme.accentSolid, 0.14)
                                border.width: 1
                                border.color: Theme.alpha(Theme.accentSolid, 0.38)

                                Text {
                                    id: idxBadge
                                    anchors.centerIn: parent
                                    text: root.currentItem.code + " / " + root.navItems.length + " · " + root.currentItem.group
                                    color: Theme.accentSolid
                                    font.family: Theme.monoFont
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 0.8
                                }
                            }
                        }

                        // Subtle tactical hairline spanning draggable open bridge
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            color: Theme.alpha(Theme.text, 0.08)
                        }

                        // Right: Search + Polarity + Close (only unique, non-duplicated actions)
                        RowLayout {
                            spacing: 7

                            // Command Search Input (filters bottom command deck live)
                            Rectangle {
                                Layout.preferredWidth: (searchInput.activeFocus || root.searchQuery !== "") ? 236 : 186
                                Layout.preferredHeight: 32
                                radius: 3
                                color: searchInput.activeFocus
                                    ? Theme.alpha(Theme._bgBase, 0.92)
                                    : Theme.alpha(Theme.bgPanel, 0.8)
                                border.width: 1
                                border.color: searchInput.activeFocus
                                    ? Theme.accentSolid
                                    : Theme.alpha(Theme.text, 0.13)
                                Behavior on Layout.preferredWidth { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 110 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 7
                                    spacing: 6

                                    Text {
                                        text: ">"
                                        color: Theme.accentSolid
                                        font.family: Theme.monoFont
                                        font.pixelSize: 12
                                        font.bold: true
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        clip: true
                                        color: Theme.text
                                        selectionColor: Theme.alpha(Theme.accentSolid, 0.32)
                                        selectedTextColor: Theme.text
                                        font.family: Theme.monoFont
                                        font.pixelSize: 11
                                        selectByMouse: true
                                        onTextChanged: root.searchQuery = text
                                        onAccepted: {
                                            if (root.matchedIndices.length > 0) {
                                                root.selectModule(root.matchedIndices[0])
                                                keyRoot.forceActiveFocus()
                                            }
                                        }
                                        Keys.onEscapePressed: {
                                            if (text !== "") root.searchQuery = ""
                                            else root.hide()
                                        }
                                        Connections {
                                            target: root
                                            function onSearchQueryChanged() {
                                                if (searchInput.text !== root.searchQuery)
                                                    searchInput.text = root.searchQuery
                                            }
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "SEARCH_MODULE"
                                            font: parent.font
                                            color: Theme.textFaint
                                            visible: parent.text === "" && !parent.activeFocus
                                        }
                                    }

                                    Rectangle {
                                        visible: root.searchQuery !== ""
                                        Layout.preferredHeight: 16
                                        Layout.preferredWidth: hitTxt.implicitWidth + 8
                                        radius: 2
                                        color: root.matchedIndices.length > 0
                                            ? Theme.alpha(Theme.accentSolid, 0.2)
                                            : Theme.alpha(Theme.danger, 0.2)
                                        Text {
                                            id: hitTxt
                                            anchors.centerIn: parent
                                            text: root.matchedIndices.length + ""
                                            color: root.matchedIndices.length > 0 ? Theme.accentSolid : Theme.danger
                                            font.family: Theme.monoFont
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        visible: root.searchQuery === "" && !searchInput.activeFocus
                                        Layout.preferredHeight: 16
                                        Layout.preferredWidth: kbdF.implicitWidth + 8
                                        radius: 2
                                        color: Theme.alpha(Theme.text, 0.07)
                                        Text {
                                            id: kbdF
                                            anchors.centerIn: parent
                                            text: "⌃F"
                                            color: Theme.textFaint
                                            font.family: Theme.monoFont
                                            font.pixelSize: 9
                                        }
                                    }

                                    LucidIcon {
                                        visible: root.searchQuery !== ""
                                        name: "close"
                                        size: 13
                                        color: Theme.textDim
                                        MouseArea {
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.searchQuery = ""
                                        }
                                    }
                                }
                            }

                            // 1-Click Global Dark/Light Polarity Switch
                            Rectangle {
                                Layout.preferredWidth: 66
                                Layout.preferredHeight: 32
                                radius: 3
                                opacity: themeToggleProc.running ? 0.65 : 1.0
                                color: darkToggleMa.containsMouse
                                    ? Theme.alpha(Theme.accentSolid, 0.14)
                                    : Theme.alpha(Theme.bgPanel, 0.8)
                                border.width: 1
                                border.color: darkToggleMa.containsMouse
                                    ? Theme.accentSolid
                                    : Theme.alpha(Theme.text, 0.13)
                                Behavior on color { ColorAnimation { duration: 100 } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    LucidIcon {
                                        name: themeToggleProc.running
                                            ? "sync"
                                            : (root.isDarkMode ? "dark_mode" : "light_mode")
                                        fill: darkToggleMa.containsMouse ? 1 : 0
                                        size: 14
                                        color: (darkToggleMa.containsMouse || themeToggleProc.running)
                                            ? Theme.accentSolid : Theme.textDim
                                    }
                                    Text {
                                        text: themeToggleProc.running ? "..." : (root.isDarkMode ? "DRK" : "LGT")
                                        color: darkToggleMa.containsMouse ? Theme.text : Theme.textDim
                                        font.family: Theme.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        font.letterSpacing: 0.6
                                    }
                                }

                                MouseArea {
                                    id: darkToggleMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !themeToggleProc.running
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: themeToggleProc.running = true
                                }
                            }

                            // Chamfered Close Button
                            ChamferBox {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                cutTL: 0; cutTR: 7; cutBL: 0; cutBR: 0
                                fillColor: closeMa.containsMouse
                                    ? Theme.alpha(Theme.danger, 0.22)
                                    : Theme.alpha(Theme.bgPanel, 0.8)
                                strokeColor: closeMa.containsMouse
                                    ? Theme.danger
                                    : Theme.alpha(Theme.text, 0.13)
                                strokeWidth: 1

                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 15
                                    color: closeMa.containsMouse ? Theme.danger : Theme.textDim
                                }

                                MouseArea {
                                    id: closeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.hide()
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // TIER 2: FULL-WIDTH ASYMMETRIC CHAMFERED VIEWPORT BAY
                // -------------------------------------------------------------
                Item {
                    id: stageContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ChamferBox {
                        anchors.fill: parent
                        cutTL: 0; cutTR: 22; cutBL: 22; cutBR: 0
                        fillColor: Theme.alpha(Theme.bgPanel, 0.74)
                        strokeColor: Theme.alpha(Theme.accentSolid, 0.28)
                        strokeWidth: 1
                        cornerBrackets: true
                        bracketLen: 16
                        bracketColor: Theme.accentSolid
                    }

                    // Top Laser Sweep Beam triggered on module switch
                    Rectangle {
                        id: scanBeam
                        x: 0
                        y: 1
                        height: 2
                        width: 0
                        opacity: 0
                        color: Theme.accentSolid

                        SequentialAnimation {
                            id: scanSweep
                            ParallelAnimation {
                                NumberAnimation { target: scanBeam; property: "opacity"; from: 0.95; to: 0.95; duration: 10 }
                                NumberAnimation {
                                    target: scanBeam
                                    property: "width"
                                    from: 0
                                    to: Math.max(200, stageContainer.width - 24)
                                    duration: 210
                                    easing.type: Easing.OutCubic
                                }
                            }
                            NumberAnimation { target: scanBeam; property: "opacity"; to: 0; duration: 180; easing.type: Easing.OutQuad }
                            PropertyAction { target: scanBeam; property: "width"; value: 0 }
                        }
                    }

                    // Active Settings Page Stage
                    Item {
                        anchors.fill: parent
                        anchors.leftMargin: 24
                        anchors.rightMargin: 20
                        anchors.topMargin: 18
                        anchors.bottomMargin: 16
                        clip: true

                        Loader {
                            id: pageLoader
                            anchors.fill: parent
                            active: win.visible
                            asynchronous: true
                            source: (win.visible && root.navItems[root.selectedIndex])
                                ? ("SettingsPages/" + root.navItems[root.selectedIndex].page + ".qml")
                                : ""

                            transform: Translate { id: pageSlide; y: 0 }

                            onLoaded: {
                                pageReveal.restart()
                                if (!searchInput.activeFocus) keyRoot.forceActiveFocus()
                            }

                            ParallelAnimation {
                                id: pageReveal
                                SequentialAnimation {
                                    PropertyAction { target: pageLoader; property: "opacity"; value: 0 }
                                    NumberAnimation {
                                        target: pageLoader
                                        property: "opacity"
                                        to: 1
                                        duration: 150
                                        easing.type: Easing.OutCubic
                                    }
                                }
                                SequentialAnimation {
                                    PropertyAction { target: pageSlide; property: "y"; value: 8 }
                                    NumberAnimation {
                                        target: pageSlide
                                        property: "y"
                                        to: 0
                                        duration: 160
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }

                        Connections {
                            target: pageLoader.item
                            ignoreUnknownSignals: true
                            function onCloseRequested() { root.hide() }
                            function onSearchFocusReleased() { keyRoot.forceActiveFocus() }
                        }
                    }
                }

                // -------------------------------------------------------------
                // TIER 3: SINGLE BOTTOM ORBITAL COMMAND DECK (10 TACTILE PADS)
                // -------------------------------------------------------------
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68

                    ChamferBox {
                        anchors.fill: parent
                        cutTL: 12; cutTR: 0; cutBL: 0; cutBR: 12
                        fillColor: Theme.alpha(Theme.bgPanel, 0.86)
                        strokeColor: Theme.alpha(Theme.text, 0.12)
                        strokeWidth: 1
                    }

                    // Equal-width tactical rail with angled cluster dividers
                    Item {
                        id: deckRail
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.topMargin: 8
                        anchors.bottomMargin: 8

                        readonly property int padSpacing: 6
                        readonly property int sepExtra: 16
                        readonly property int padW: Math.max(48, Math.floor((width - (root.navItems.length - 1) * padSpacing - 2 * sepExtra) / root.navItems.length))

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: parent.height
                            spacing: deckRail.padSpacing

                            Repeater {
                                model: root.navItems

                                delegate: Item {
                                    id: deckPad
                                    required property var modelData
                                    required property int index
                                    readonly property bool isSelected: root.selectedIndex === index
                                    readonly property bool isMatch: root.matchesQuery(modelData)
                                    readonly property bool showGroupGap: index === 4 || index === 9

                                    width: deckRail.padW + (showGroupGap ? deckRail.sepExtra : 0)
                                    height: deckRail.height
                                    opacity: isMatch ? 1.0 : 0.22
                                    Behavior on opacity { NumberAnimation { duration: 130 } }

                                    // Angled slash separator between VISUAL / I/O LINK / CORE
                                    Text {
                                        visible: deckPad.showGroupGap
                                        x: 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "/"
                                        color: Theme.alpha(Theme.accentSolid, 0.45)
                                        font.family: Theme.monoFont
                                        font.pixelSize: 16
                                        font.bold: true
                                    }

                                    // Uniform-width Chamfered Pad
                                    Item {
                                        anchors.fill: parent
                                        anchors.leftMargin: deckPad.showGroupGap ? deckRail.sepExtra : 0
                                        transform: Translate {
                                            y: deckPad.isSelected ? -2 : 0
                                            Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                        }

                                        ChamferBox {
                                            anchors.fill: parent
                                            cutTL: 0; cutTR: 9; cutBL: 0; cutBR: 0
                                            fillColor: deckPad.isSelected
                                                ? Theme.alpha(Theme.accentSolid, 0.18)
                                                : (padMa.containsMouse
                                                    ? Theme.alpha(Theme.text, 0.08)
                                                    : Theme.alpha(Theme.bgCard, 0.48))
                                            strokeColor: deckPad.isSelected
                                                ? Theme.accentSolid
                                                : (root.searchQuery !== "" && deckPad.isMatch
                                                    ? Theme.alpha(Theme.accent2, 0.7)
                                                    : (padMa.containsMouse ? Theme.alpha(Theme.accentSolid, 0.5) : Theme.alpha(Theme.text, 0.08)))
                                            strokeWidth: deckPad.isSelected ? 1.5 : 1
                                        }

                                        // Bottom illuminated energy bar on active sector
                                        Rectangle {
                                            visible: deckPad.isSelected
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            height: 2
                                            color: Theme.accentSolid
                                        }

                                        // Top-left sector index
                                        Text {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.leftMargin: 7
                                            anchors.topMargin: 4
                                            text: deckPad.modelData.code
                                            color: deckPad.isSelected ? Theme.accentSolid : Theme.textFaint
                                            font.family: Theme.monoFont
                                            font.pixelSize: 8
                                            font.bold: deckPad.isSelected
                                        }

                                        // Top-right active diamond pip
                                        Rectangle {
                                            visible: deckPad.isSelected
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.rightMargin: 10
                                            anchors.topMargin: 5
                                            width: 4; height: 4
                                            rotation: 45
                                            color: Theme.accentSolid
                                        }

                                        // Center Icon + Crisp Label
                                        Column {
                                            anchors.centerIn: parent
                                            anchors.verticalCenterOffset: 2
                                            spacing: 3

                                            LucidIcon {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                name: deckPad.modelData.icon
                                                fill: deckPad.isSelected ? 1 : 0
                                                size: 17
                                                color: deckPad.isSelected
                                                    ? Theme.accentSolid
                                                    : (padMa.containsMouse ? Theme.text : Theme.textDim)
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: deckPad.modelData.shortName
                                                color: deckPad.isSelected ? Theme.text : Theme.textDim
                                                font.family: Theme.monoFont
                                                font.pixelSize: 9
                                                font.bold: deckPad.isSelected
                                                font.letterSpacing: 0.7
                                            }
                                        }

                                        MouseArea {
                                            id: padMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.selectModule(deckPad.index)
                                                keyRoot.forceActiveFocus()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
