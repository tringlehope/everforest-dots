import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: osd
    screen: Theme.primaryScreen()
    property bool showing: false
    property bool isScrolling: false

    function show(scrolling) {
        osd.isScrolling = !!scrolling;
        osd.showing = true;
        hideTimer.restart();
    }

    visible: osdTrans.y > -90 || showing
    exclusiveZone: -1
    anchors { top: true }
    margins.top: Theme.topBarHeight + 8
    implicitWidth: 260
    implicitHeight: 72
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-osd"
    mask: Region {}

    Timer {
        id: hideTimer
        interval: 1100
        onTriggered: osd.showing = false
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: 248
        height: 54
        radius: Theme.r(18)
        color: Theme.bgSurface
        border.color: Theme.accent
        border.width: 3

        scale: osd.showing ? 1.0 : 0.92
        Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
        transform: Translate {
            id: osdTrans
            y: osd.showing ? 0 : -96
            Behavior on y { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 7
            spacing: 6

            Repeater {
                model: [
                    { label: "Dwindle", icon: "\uf009", scrolling: false },
                    { label: "Scrolling", icon: "\uf0db", scrolling: true }
                ]
                delegate: Rectangle {
                    readonly property bool isActive: osd.isScrolling === modelData.scrolling
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.r(isActive ? 11 : 15)
                    color: isActive ? Theme.accentWarm : Theme.bgPill
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on radius { SpringAnimation { spring: 4.2; damping: 0.26; epsilon: 0.005 } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: modelData.icon
                            font.family: Theme.iconFont
                            font.pixelSize: 13
                            color: isActive ? Theme.accentOn : Theme.fgMuted
                        }
                        Text {
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            color: isActive ? Theme.accentOn : Theme.fgMuted
                        }
                    }
                }
            }
        }
    }
}
