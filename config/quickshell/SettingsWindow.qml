// ~/.config/quickshell/SettingsWindow.qml
// Soft Glass Settings Window — airy rounded surfaces, gentle ambient glow,
// floating pill navigation dock with System & Keybinds placed first.
// Full IPC and keyboard navigation compatibility.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "SettingsPages"
import "icons"

Scope {
    id: root

    property bool showing: false
    property int selectedIndex: 0
    property string searchQuery: ""
    // Lazy tab cache: visited pages stay instantiated across tab switches so
    // switching tabs is instant and preserves scroll & state. Evicted after idle close.
    property var loadedPages: ({})

    function markPageLoaded(idx) {
        const item = root.navItems[idx]
        if (!item || root.loadedPages[item.key]) return
        const next = Object.assign({}, root.loadedPages)
        next[item.key] = true
        root.loadedPages = next
    }

    Timer {
        id: cacheEvictTimer
        interval: 120000
        onTriggered: if (!root.showing) root.loadedPages = ({})
    }

    readonly property bool isDarkMode: (0.2126 * Theme._bgBase.r + 0.7152 * Theme._bgBase.g + 0.0722 * Theme._bgBase.b) <= 0.5

    Process {
        id: themeToggleProc
        command: ["python3", Quickshell.env("HOME") + "/.config/lilzieus/bin/theme.py", "toggle"]
    }

    readonly property var navItems: [
        // Core (first!)
        {
            group: "Core", key: "system", name: "System", shortName: "System",
            icon: "computer", page: "SystemPage",
            keywords: "cpu gpu ram memory network telemetry uptime os host avatar info privacy lyrics weather ip"
        },
        {
            group: "Core", key: "keybinds", name: "Keybinds", shortName: "Keybinds",
            icon: "keyboard_command_key", page: "KeybindsPage",
            keywords: "shortcut hotkey bind custom browser screenshot super key"
        },
        // Visual
        {
            group: "Visual", key: "appearance", name: "Appearance", shortName: "Appear",
            icon: "palette", page: "AppearancePage",
            keywords: "blur gaps border rounding corner animation layout float workspace font opacity performance battery shadow speed"
        },
        {
            group: "Visual", key: "themes", name: "Themes", shortName: "Themes",
            icon: "style", page: "ThemesPage",
            keywords: "color palette preset matugen dark light profile scheme"
        },
        {
            group: "Visual", key: "wallpapers", name: "Wallpaper", shortName: "Walls",
            icon: "wallpaper", page: "WallpaperPage",
            keywords: "wallpaper background live mp4 mpvpaper awww transition rotate timer random battery scaling"
        },
        {
            group: "Visual", key: "dock", name: "Dock & Wave", shortName: "Dock",
            icon: "dock_to_bottom", page: "DockPage",
            keywords: "notch bottom pins autohide visualizer cava spectrum audio wave"
        },
        // Devices & Connectivity
        {
            group: "Devices", key: "display", name: "Display", shortName: "Display",
            icon: "monitor", page: "DisplayPage",
            keywords: "screen monitor resolution refresh rate hz scale rotation transform main external hdmi"
        },
        {
            group: "Devices", key: "sound", name: "Audio", shortName: "Audio",
            icon: "volume_up", page: "AudioPage",
            keywords: "sound volume pipewire output input microphone mic speaker headphones port mute"
        },
        {
            group: "Devices", key: "input", name: "Input", shortName: "Input",
            icon: "mouse", page: "InputPage",
            keywords: "mouse pointer sensitivity acceleration touchpad natural scroll tap keyboard layout xkb"
        },
        {
            group: "Devices", key: "network", name: "Network", shortName: "Network",
            icon: "wifi", page: "NetworkPage",
            keywords: "wifi wireless ethernet lan internet ssid password connection"
        },
        {
            group: "Devices", key: "bluetooth", name: "Bluetooth", shortName: "Bluetooth",
            icon: "bluetooth", page: "BluetoothPage",
            keywords: "bt pair connect headphones speaker wireless devices"
        }
    ]

    function matchesQuery(item) {
        const q = root.searchQuery.trim().toLowerCase()
        if (q === "") return true
        const hay = (item.name + " " + item.shortName + " " + item.group + " " + item.key + " " + (item.keywords || "")).toLowerCase()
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
        root.selectedIndex = idx
        if (root.showing) root.markPageLoaded(idx)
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
        cacheEvictTimer.stop()
        root.markPageLoaded(root.selectedIndex)
        root.showing = true
    }

    function hide() {
        root.showing = false
        root.searchQuery = ""
        cacheEvictTimer.restart()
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
        color: Theme.alpha(Theme._bgBase, Math.min(Math.max(0.94, Theme.bgAlpha), 254 / 255))

        implicitWidth: 1160
        implicitHeight: 740
        minimumSize.width: 840
        minimumSize.height: 540

        onClosed: {
            root.showing = false
            root.searchQuery = ""
            cacheEvictTimer.restart()
        }

        onVisibleChanged: {
            if (visible) {
                cacheEvictTimer.stop()
                root.markPageLoaded(root.selectedIndex)
                keyRoot.forceActiveFocus()
            } else {
                cacheEvictTimer.restart()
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

            // Soft GPU-accelerated Ambient Glow Backdrop (zero CPU Canvas repaints)
            Shape {
                id: ambientGlow
                anchors.fill: parent
                readonly property real w: Math.max(1, width)
                readonly property real h: Math.max(1, height)
                readonly property real maxDim: Math.max(w, h)

                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: ambientGlow.w * 0.14
                        centerY: ambientGlow.h * 0.08
                        focalX: centerX
                        focalY: centerY
                        centerRadius: ambientGlow.maxDim * 0.52
                        GradientStop { position: 0.0; color: Theme.alpha(Theme.accentSolid, root.isDarkMode ? 0.10 : 0.08) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                    startX: 0; startY: 0
                    PathLine { x: ambientGlow.w; y: 0 }
                    PathLine { x: ambientGlow.w; y: ambientGlow.h }
                    PathLine { x: 0; y: ambientGlow.h }
                    PathLine { x: 0; y: 0 }
                }

                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: ambientGlow.w * 0.88
                        centerY: ambientGlow.h * 0.92
                        focalX: centerX
                        focalY: centerY
                        centerRadius: ambientGlow.maxDim * 0.48
                        GradientStop { position: 0.0; color: Theme.alpha(Theme.accent2, root.isDarkMode ? 0.07 : 0.05) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                    startX: 0; startY: 0
                    PathLine { x: ambientGlow.w; y: 0 }
                    PathLine { x: ambientGlow.w; y: ambientGlow.h }
                    PathLine { x: 0; y: ambientGlow.h }
                    PathLine { x: 0; y: 0 }
                }
            }

            // =================================================================
            // SOFT 3-TIER GLASS SHELL
            //   1. Draggable Pill Header (brand, active pill, search, theme, close)
            //   2. Soft Frosted Content Stage (radius 22)
            //   3. Floating Glass Pill Dock (Core [System, Keybinds] | Visual | Devices)
            // =================================================================
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                // -------------------------------------------------------------
                // TIER 1: SOFT DRAGGABLE HEADER BAR (44px)
                // -------------------------------------------------------------
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42

                    // Native drag handle across empty header space
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onPressed: win.startSystemMove()
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 10

                        // Left: Soft squircle emblem + Settings title + active section pill
                        RowLayout {
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 12
                                color: Theme.alpha(Theme.accentSolid, 0.14)
                                border.width: 1
                                border.color: Theme.alpha(Theme.accentSolid, 0.28)

                                LucidIcon {
                                    anchors.centerIn: parent
                                    name: "tune"
                                    fill: 1
                                    size: 17
                                    color: Theme.accentSolid
                                }
                            }

                            Text {
                                text: "Settings"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.bold: true
                                font.letterSpacing: 0.2
                            }

                            Rectangle {
                                Layout.preferredHeight: 24
                                Layout.preferredWidth: ctxRow.implicitWidth + 18
                                radius: 12
                                color: Theme.alpha(Theme.accentSolid, 0.11)
                                border.width: 1
                                border.color: Theme.alpha(Theme.accentSolid, 0.22)

                                Row {
                                    id: ctxRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6; height: 6
                                        radius: 3
                                        color: Theme.accentSolid
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.currentItem.group + "  ·  " + root.currentItem.name
                                        color: Theme.accentSolid
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Right: Soft Pill Search + Dark/Light Pill + Circular Close
                        RowLayout {
                            spacing: 8

                            // Soft Pill Search Input
                            Rectangle {
                                Layout.preferredWidth: (searchInput.activeFocus || root.searchQuery !== "") ? 246 : 198
                                Layout.preferredHeight: 34
                                radius: 17
                                color: searchInput.activeFocus
                                    ? Theme.alpha(Theme._bgBase, 0.90)
                                    : Theme.alpha(Theme.bgPanel, 0.78)
                                border.width: 1
                                border.color: searchInput.activeFocus
                                    ? Theme.alpha(Theme.accentSolid, 0.75)
                                    : Theme.alpha(Theme.text, 0.10)
                                Behavior on Layout.preferredWidth { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 130 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 9
                                    spacing: 7

                                    LucidIcon {
                                        name: "search"
                                        size: 14
                                        color: searchInput.activeFocus ? Theme.accentSolid : Theme.textFaint
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        clip: true
                                        color: Theme.text
                                        selectionColor: Theme.alpha(Theme.accentSolid, 0.30)
                                        selectedTextColor: Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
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
                                            text: "Search settings..."
                                            font: parent.font
                                            color: Theme.textFaint
                                            visible: parent.text === "" && !parent.activeFocus
                                        }
                                    }

                                    Rectangle {
                                        visible: root.searchQuery !== ""
                                        Layout.preferredHeight: 18
                                        Layout.preferredWidth: hitTxt.implicitWidth + 10
                                        radius: 9
                                        color: root.matchedIndices.length > 0
                                            ? Theme.alpha(Theme.accentSolid, 0.18)
                                            : Theme.alpha(Theme.danger, 0.18)
                                        Text {
                                            id: hitTxt
                                            anchors.centerIn: parent
                                            text: root.matchedIndices.length + ""
                                            color: root.matchedIndices.length > 0 ? Theme.accentSolid : Theme.danger
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        visible: root.searchQuery === "" && !searchInput.activeFocus
                                        Layout.preferredHeight: 18
                                        Layout.preferredWidth: kbdF.implicitWidth + 10
                                        radius: 9
                                        color: Theme.alpha(Theme.text, 0.065)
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

                            // 1-Click Soft Pill Dark/Light Switch
                            Rectangle {
                                Layout.preferredWidth: 78
                                Layout.preferredHeight: 34
                                radius: 17
                                opacity: themeToggleProc.running ? 0.65 : 1.0
                                color: darkToggleMa.containsMouse
                                    ? Theme.alpha(Theme.accentSolid, 0.14)
                                    : Theme.alpha(Theme.bgPanel, 0.78)
                                border.width: 1
                                border.color: darkToggleMa.containsMouse
                                    ? Theme.alpha(Theme.accentSolid, 0.55)
                                    : Theme.alpha(Theme.text, 0.10)
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 5
                                    LucidIcon {
                                        name: themeToggleProc.running
                                            ? "sync"
                                            : (root.isDarkMode ? "dark_mode" : "light_mode")
                                        fill: darkToggleMa.containsMouse ? 1 : 0
                                        size: 15
                                        color: (darkToggleMa.containsMouse || themeToggleProc.running)
                                            ? Theme.accentSolid : Theme.textDim
                                    }
                                    Text {
                                        text: themeToggleProc.running ? "..." : (root.isDarkMode ? "Dark" : "Light")
                                        color: darkToggleMa.containsMouse ? Theme.text : Theme.textDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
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

                            // Soft Circular Close Button
                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 17
                                color: closeMa.containsMouse
                                    ? Theme.alpha(Theme.danger, 0.18)
                                    : Theme.alpha(Theme.bgPanel, 0.78)
                                border.width: 1
                                border.color: closeMa.containsMouse
                                    ? Theme.alpha(Theme.danger, 0.65)
                                    : Theme.alpha(Theme.text, 0.10)
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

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
                // TIER 2: SOFT FROSTED CONTENT VIEWPORT (radius 22)
                // -------------------------------------------------------------
                Rectangle {
                    id: stageContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 22
                    color: Theme.alpha(Theme.bgPanel, 0.74)
                    border.width: 1
                    border.color: Theme.alpha(Theme.text, 0.085)

                    // Subtle top edge luminous highlight
                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 36
                        anchors.rightMargin: 36
                        height: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: Theme.alpha(Theme.accentSolid, 0.35) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    // Active Settings Page Stage (per-tab lazy cache: never reloads visited tabs)
                    Item {
                        anchors.fill: parent
                        anchors.leftMargin: 26
                        anchors.rightMargin: 22
                        anchors.topMargin: 20
                        anchors.bottomMargin: 18
                        clip: true

                        Repeater {
                            model: root.navItems

                            delegate: Item {
                                id: tabSlot
                                required property var modelData
                                required property int index

                                readonly property bool isCurrent: root.selectedIndex === index
                                readonly property bool isLoaded: !!root.loadedPages[modelData.key]

                                anchors.fill: parent
                                visible: win.visible && isCurrent
                                opacity: (isCurrent && tabLoader.status === Loader.Ready) ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }

                                Loader {
                                    id: tabLoader
                                    anchors.fill: parent
                                    active: tabSlot.isLoaded
                                    asynchronous: true
                                    source: tabSlot.isLoaded
                                        ? ("SettingsPages/" + tabSlot.modelData.page + ".qml")
                                        : ""
                                    visible: tabSlot.visible

                                    onLoaded: {
                                        if (tabSlot.isCurrent && win.visible && !searchInput.activeFocus)
                                            keyRoot.forceActiveFocus()
                                    }
                                }

                                Connections {
                                    target: tabLoader.item
                                    ignoreUnknownSignals: true
                                    function onCloseRequested() { root.hide() }
                                    function onSearchFocusReleased() { keyRoot.forceActiveFocus() }
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // TIER 3: FLOATING GLASS PILL DOCK (System & Keybinds first)
                // -------------------------------------------------------------
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    radius: 22
                    color: Theme.alpha(Theme.bgPanel, 0.84)
                    border.width: 1
                    border.color: Theme.alpha(Theme.text, 0.085)

                    Item {
                        id: deckRail
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.topMargin: 7
                        anchors.bottomMargin: 7

                        readonly property int padSpacing: 5
                        readonly property int sepExtra: 18
                        readonly property int padW: Math.max(52, Math.floor((width - (root.navItems.length - 1) * padSpacing - 2 * sepExtra) / root.navItems.length))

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
                                    // Group dividers: [System, Keybinds] | [Appear, Themes, Walls, Dock] | [Display, Audio, Input, Net, BT]
                                    readonly property bool showGroupGap: index === 2 || index === 6

                                    width: deckRail.padW + (showGroupGap ? deckRail.sepExtra : 0)
                                    height: deckRail.height
                                    opacity: isMatch ? 1.0 : 0.24
                                    Behavior on opacity { NumberAnimation { duration: 150 } }

                                    // Soft vertical pill divider between Core / Visual / Devices
                                    Rectangle {
                                        visible: deckPad.showGroupGap
                                        x: Math.round((deckRail.sepExtra - 1) * 0.5) - 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 1
                                        height: 24
                                        radius: 1
                                        color: Theme.alpha(Theme.text, 0.12)
                                    }

                                    // Soft Rounded Squircle Tab
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.leftMargin: deckPad.showGroupGap ? deckRail.sepExtra : 0
                                        radius: 15
                                        color: deckPad.isSelected
                                            ? Theme.alpha(Theme.accentSolid, 0.16)
                                            : (padMa.containsMouse
                                                ? Theme.alpha(Theme.text, 0.065)
                                                : "transparent")
                                        border.width: 1
                                        border.color: deckPad.isSelected
                                            ? Theme.alpha(Theme.accentSolid, 0.36)
                                            : (root.searchQuery !== "" && deckPad.isMatch
                                                ? Theme.alpha(Theme.accent2, 0.55)
                                                : "transparent")

                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        Behavior on border.color { ColorAnimation { duration: 100 } }

                                        // Soft glowing bottom active pill indicator
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 4
                                            width: deckPad.isSelected ? 22 : 0
                                            height: 3
                                            radius: 1.5
                                            color: Theme.accentSolid
                                            opacity: deckPad.isSelected ? 0.95 : 0.0
                                            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                            Behavior on opacity { NumberAnimation { duration: 100 } }
                                        }

                                        // Centered Icon + Clean Friendly Label
                                        Column {
                                            anchors.centerIn: parent
                                            anchors.verticalCenterOffset: -2
                                            spacing: 3
                                            width: parent.width - 8

                                            LucidIcon {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                name: deckPad.modelData.icon
                                                fill: deckPad.isSelected ? 1 : 0
                                                size: 18
                                                color: deckPad.isSelected
                                                    ? Theme.accentSolid
                                                    : (padMa.containsMouse ? Theme.text : Theme.textDim)
                                            }

                                            Text {
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                elide: Text.ElideRight
                                                text: deckPad.modelData.shortName
                                                color: deckPad.isSelected ? Theme.text : Theme.textDim
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.weight: deckPad.isSelected ? Font.DemiBold : Font.Medium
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
