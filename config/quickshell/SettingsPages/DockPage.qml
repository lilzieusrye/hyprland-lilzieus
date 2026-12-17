// ~/.config/quickshell/SettingsPages/DockPage.qml
// Clean controls for the bottom Notch Dock & Stereo Audio Wave (synced live via state/dock.json).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: page

    readonly property string stateDir: Quickshell.env("HOME") + "/.config/quickshell/state"
    readonly property string cfgPath: stateDir + "/dock.json"
    readonly property string pinsPath: stateDir + "/dock-pins.json"

    property bool dockEnabled: true
    property bool autoHide: true
    property bool waveEnabled: true
    property bool waveOnTop: false
    property var pinnedIds: []

    function saveConfig() {
        cfgFile.setText(JSON.stringify({
            dockEnabled: page.dockEnabled,
            autoHide: page.autoHide,
            waveEnabled: page.waveEnabled,
            waveOnTop: page.waveOnTop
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
        height: 58
        radius: 10
        color: Theme.bgCard
        border.width: 1
        border.color: rowMouse.containsMouse ? Theme.borderAccent : Theme.border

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

            Rectangle {
                width: 42
                height: 22
                radius: 11
                color: rowRoot.checked ? Theme.accentSolid : Theme.trackBg
                border.width: 1
                border.color: rowRoot.checked ? Theme.accentSolid : Theme.borderAccent
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 16
                    height: 16
                    radius: 8
                    y: 2
                    x: rowRoot.checked ? 22 : 2
                    color: rowRoot.checked ? Theme._bgBase : Theme.textDim
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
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

            // Header
            Text {
                text: "DOCK & AUDIO WAVE"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 16
                font.bold: true
                bottomPadding: 2
            }
            Text {
                text: "Bottom notch dock with concave flares and PipeWire-gated stereo visualizer."
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 11
                bottomPadding: 8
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

            ToggleRow {
                title: "Render Wave Above Windows"
                desc: "OFF = sits behind windows on wallpaper (recommended); ON = stays above normal windows"
                checked: page.waveOnTop
                onToggled: v => { page.waveOnTop = v; page.saveConfig() }
            }

            // Quick test button for Wave preview
            Rectangle {
                width: contentCol.width
                height: 44
                radius: 10
                color: demoMouse.containsMouse ? Theme.alpha(Theme.accentSolid, 0.16) : Theme.bgCard
                border.width: 1
                border.color: demoMouse.containsMouse ? Theme.accentSolid : Theme.border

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
                    height: 46
                    radius: 9
                    color: Theme.bgCard
                    border.width: 1
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        Image {
                            width: 24
                            height: 24
                            source: page.appIcon(modelData)
                            sourceSize.width: 48
                            sourceSize.height: 48
                            smooth: true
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
                            width: 28; height: 26; radius: 6
                            visible: index > 0
                            color: upMa.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                            Text {
                                anchors.centerIn: parent; text: "↑"
                                color: Theme.textDim; font.family: Theme.fontFamily; font.pixelSize: 13
                            }
                            MouseArea {
                                id: upMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: page.movePin(index, -1)
                            }
                        }

                        // Move down
                        Rectangle {
                            width: 28; height: 26; radius: 6
                            visible: index < page.pinnedIds.length - 1
                            color: dnMa.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                            Text {
                                anchors.centerIn: parent; text: "↓"
                                color: Theme.textDim; font.family: Theme.fontFamily; font.pixelSize: 13
                            }
                            MouseArea {
                                id: dnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: page.movePin(index, 1)
                            }
                        }

                        // Remove
                        Rectangle {
                            width: 28; height: 26; radius: 6
                            color: rmMa.containsMouse ? Theme.alpha(Theme.danger, 0.22) : "transparent"
                            Text {
                                anchors.centerIn: parent; text: "×"
                                color: rmMa.containsMouse ? Theme.danger : Theme.textDim
                                font.family: Theme.fontFamily; font.pixelSize: 15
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
