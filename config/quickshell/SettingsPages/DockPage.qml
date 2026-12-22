// ~/.config/quickshell/SettingsPages/DockPage.qml
// Clean controls for the bottom Notch Dock & Stereo Audio Wave (synced live via state/dock.json).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../icons"

Item {
    id: page

    readonly property string stateDir: Quickshell.env("HOME") + "/.config/quickshell/state"
    readonly property string cfgPath: stateDir + "/dock.json"
    readonly property string pinsPath: stateDir + "/dock-pins.json"

    property bool dockEnabled: true
    property bool autoHide: true
    property bool waveEnabled: true
    property bool waveOnTop: false
    property string wavePosition: "bottom"
    property var pinnedIds: []

    function saveConfig() {
        cfgFile.setText(JSON.stringify({
            dockEnabled: page.dockEnabled,
            autoHide: page.autoHide,
            waveEnabled: page.waveEnabled,
            waveOnTop: page.waveOnTop,
            wavePosition: page.wavePosition
        }, null, 2) + "\n")
    }

    function savePins() {
        pinsFile.setText(JSON.stringify(page.pinnedIds, null, 2) + "\n")
    }

    function removePin(id) {
        page.pinnedIds = page.pinnedIds.filter(x => x !== id)
        page.savePins()
    }

    function movePin(idx, delta) {
        const next = idx + delta
        if (next < 0 || next >= page.pinnedIds.length) return
        const arr = page.pinnedIds.slice()
        const tmp = arr[idx]
        arr[idx] = arr[next]
        arr[next] = tmp
        page.pinnedIds = arr
        page.savePins()
    }

    function appLabel(id) {
        const bare = String(id || "").replace(/\.desktop$/i, "")
        const de = DesktopEntries.byId(bare) || DesktopEntries.heuristicLookup(bare)
        return (de && de.name) ? de.name : bare
    }

    function appIcon(id) {
        const bare = String(id || "").replace(/\.desktop$/i, "")
        const de = DesktopEntries.byId(bare) || DesktopEntries.heuristicLookup(bare)
        if (de && de.icon) {
            const p = Quickshell.iconPath(de.icon, true)
            if (p) return p
        }
        return Quickshell.iconPath(bare.toLowerCase(), true) || ""
    }

    FileView {
        id: cfgFile
        path: page.cfgPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                if (typeof s.dockEnabled === "boolean") page.dockEnabled = s.dockEnabled
                if (typeof s.autoHide === "boolean") page.autoHide = s.autoHide
                if (typeof s.waveEnabled === "boolean") page.waveEnabled = s.waveEnabled
                if (typeof s.waveOnTop === "boolean") page.waveOnTop = s.waveOnTop
                if (s.wavePosition === "top" || s.wavePosition === "bottom") page.wavePosition = s.wavePosition
            } catch (e) {}
        }
    }

    FileView {
        id: pinsFile
        path: page.pinsPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const arr = JSON.parse(text())
                if (Array.isArray(arr)) page.pinnedIds = arr
            } catch (e) {}
        }
    }

    component ToggleRow: Rectangle {
        id: rowRoot
        property string title: ""
        property string desc: ""
        property bool checked: false
        signal toggled(bool nextVal)

        width: contentCol.width
        height: 60
        radius: 4
        color: Theme.alpha(Theme.bgCard, 0.72)
        border.width: 1
        border.color: rowMouse.containsMouse ? Theme.alpha(Theme.text, 0.16) : Theme.alpha(Theme.text, 0.08)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: rowRoot.title
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                }
                Text {
                    text: rowRoot.desc
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            SSwitch {
                checked: rowRoot.checked
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: rowRoot.toggled(!rowRoot.checked)
        }
    }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentCol
            width: parent.width - 8
            spacing: 10

            SHeader {
                title: "DOCK & AUDIO WAVE"
                subtitle: "Bottom notch dock with concave flares and PipeWire-gated stereo visualizer"
            }

            // ---- Dock controls ----
            Text {
                text: "NOTCH DOCK"
                color: Theme.textFaint
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                topPadding: 2
            }

            ToggleRow {
                title: "Enable Bottom Dock"
                desc: "Show the centered notch dock with launcher button and running app indicators"
                checked: page.dockEnabled
                onToggled: v => { page.dockEnabled = v; page.saveConfig() }
            }

            ToggleRow {
                title: "Always Auto-Hide"
                desc: "Keep dock tucked away and slide up smoothly when hovering the bottom-center edge"
                checked: page.autoHide
                onToggled: v => { page.autoHide = v; page.saveConfig() }
            }

            // ---- Audio Wave controls ----
            Text {
                text: "STEREO AUDIO WAVE"
                color: Theme.textFaint
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                topPadding: 10
            }

            ToggleRow {
                title: "Enable Audio Visualizer"
                desc: "Edge-to-edge stereo cava spectrum bars synced to theme accent (0% idle CPU)"
                checked: page.waveEnabled
                onToggled: v => { page.waveEnabled = v; page.saveConfig() }
            }

            // Wave screen edge selector (Bottom / Top)
            Rectangle {
                width: contentCol.width
                height: 60
                radius: 4
                color: Theme.alpha(Theme.bgCard, 0.68)
                border.width: 1
                border.color: Theme.alpha(Theme.accentSolid, 0.22)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 14

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: "Wave Position"
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                        }
                        Text {
                            text: "Anchor the audio spectrum to the bottom edge or hang it from the top edge"
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Row {
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "bottom", label: "BOTTOM" },
                                { id: "top",    label: "TOP" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: page.wavePosition === modelData.id
                                width: 74
                                height: 30
                                radius: 3
                                color: active
                                    ? Theme.alpha(Theme.accentSolid, 0.18)
                                    : (posBtnMa.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.04))
                                border.width: 1
                                border.color: active ? Theme.alpha(Theme.accentSolid, 0.6) : Theme.alpha(Theme.text, 0.08)

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: active ? Theme.accentSolid : Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: active
                                }
                                MouseArea {
                                    id: posBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (page.wavePosition !== modelData.id) {
                                            page.wavePosition = modelData.id
                                            page.saveConfig()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ToggleRow {
                title: "Render Wave Above Windows"
                desc: "OFF = sits behind windows on wallpaper (recommended); ON = stays above normal windows"
                checked: page.waveOnTop
                onToggled: v => { page.waveOnTop = v; page.saveConfig() }
            }

            // Quick test button for Wave preview
            Rectangle {
                width: contentCol.width
                height: 46
                radius: 4
                color: demoMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.14) : Theme.alpha(Theme.bgCard, 0.72)
                border.width: 1
                border.color: demoMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.55) : Theme.alpha(Theme.text, 0.08)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    Text {
                        Layout.fillWidth: true
                        text: "Toggle Wave Preview (Demo Signal)"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }
                    Text {
                        text: "PREVIEW"
                        color: Theme.accentSolid
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                }
                MouseArea {
                    id: demoMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["qs", "ipc", "call", "audiowave", "demo"])
                }
            }

            // ---- Pinned Apps reorder/remove ----
            Text {
                text: "PINNED APPS (" + page.pinnedIds.length + ")"
                color: Theme.textFaint
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                topPadding: 10
            }
            Text {
                text: "Right-click any running app on the dock to pin it. Reorder or unpin below."
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 11
                bottomPadding: 4
            }

            Repeater {
                model: page.pinnedIds
                delegate: Rectangle {
                    required property string modelData
                    required property int index

                    width: contentCol.width
                    height: 48
                    radius: 3
                    color: Theme.alpha(Theme.bgCard, 0.72)
                    border.width: 1
                    border.color: Theme.alpha(Theme.text, 0.08)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        Item {
                            width: 26
                            height: 26
                            readonly property string tonalSlot: LucidAppIcons.slotFor(modelData, "", page.appLabel(modelData))

                            TonalAppIcon {
                                anchors.centerIn: parent
                                visible: parent.tonalSlot !== "" && valid
                                slot: parent.tonalSlot
                                size: 26
                            }
                            Image {
                                anchors.centerIn: parent
                                visible: parent.tonalSlot === ""
                                width: 24
                                height: 24
                                source: parent.tonalSlot === "" ? page.appIcon(modelData) : ""
                                sourceSize.width: 48
                                sourceSize.height: 48
                                smooth: true
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: page.appLabel(modelData)
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        // Move up
                        Rectangle {
                            width: 28; height: 26; radius: 3
                            visible: index > 0
                            color: upMa.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                            LucidIcon {
                                anchors.centerIn: parent; name: "arrow_upward"; size: 15
                                color: upMa.containsMouse ? Theme.text : Theme.textDim
                            }
                            MouseArea {
                                id: upMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: page.movePin(index, -1)
                            }
                        }

                        // Move down
                        Rectangle {
                            width: 28; height: 26; radius: 3
                            visible: index < page.pinnedIds.length - 1
                            color: dnMa.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                            LucidIcon {
                                anchors.centerIn: parent; name: "arrow_downward"; size: 15
                                color: dnMa.containsMouse ? Theme.text : Theme.textDim
                            }
                            MouseArea {
                                id: dnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: page.movePin(index, 1)
                            }
                        }

                        // Remove
                        Rectangle {
                            width: 28; height: 26; radius: 3
                            color: rmMa.containsMouse ? Theme.alpha(Theme.danger, 0.22) : "transparent"
                            LucidIcon {
                                anchors.centerIn: parent; name: "close"; size: 15
                                color: rmMa.containsMouse ? Theme.danger : Theme.textDim
                            }
                            MouseArea {
                                id: rmMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: page.removePin(modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
