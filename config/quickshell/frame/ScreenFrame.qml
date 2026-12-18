import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

Scope {
    id: root
    readonly property int cornerR: 23
    readonly property int ov: 2

    PanelWindow {
        screen: Theme.primaryScreen()
        anchors { left: true; top: true; bottom: true }
        implicitWidth: Theme.frameThickness
        exclusiveZone: Theme.frameThickness
        color: Theme.bgFrame
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "qs-frame"
        visible: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned && !Theme.maxMode)
    }

    PanelWindow {
        screen: Theme.primaryScreen()
        anchors { right: true; top: true; bottom: true }
        implicitWidth: Theme.frameThickness
        exclusiveZone: Theme.frameThickness
        color: Theme.bgFrame
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "qs-frame"
        visible: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned && !Theme.maxMode)
    }

    PanelWindow {
        screen: Theme.primaryScreen()
        anchors { left: true; right: true; bottom: true }
        implicitHeight: Theme.frameThickness
        exclusiveZone: Theme.frameThickness
        color: Theme.bgFrame
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "qs-frame"
        visible: (Theme.showFrame && !Theme.isWin7 && !Theme.dockPinned && !Theme.maxMode)
    }

    component CornerCutout: PanelWindow {
        id: cw
        screen: Theme.primaryScreen()
        property bool isLeft: true
        property bool isTop: true
        readonly property int ox: Theme.dockPinned ? 0 : Math.min(root.ov, Theme.frameThickness)
        readonly property int oy: isTop ? root.ov : (Theme.dockPinned ? 0 : Math.min(root.ov, Theme.frameThickness))

        implicitWidth: root.cornerR + ox
        implicitHeight: root.cornerR + oy
        exclusiveZone: -1
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "qs-corner"
        visible: (Theme.showFrame && !Theme.isWin7 && (isTop || !Theme.dockPinned) && !Theme.maxMode)
        mask: Region {}

        margins {
            left:   isLeft  ? (Theme.dockPinned ? 0 : Theme.frameThickness - ox) : 0
            right:  !isLeft ? (Theme.dockPinned ? 0 : Theme.frameThickness - ox) : 0
            top:    isTop   ? Math.max(0, Theme.topBarHeight - oy) : 0
            bottom: !isTop  ? (Theme.dockPinned ? 0 : Theme.frameThickness - oy) : 0
        }

        Item {
            anchors.fill: parent
            clip: true

            Rectangle {
                readonly property int r: root.cornerR
                readonly property int pad: 32
                x: cw.isLeft ? (cw.ox - pad) : -(r + pad)
                y: cw.isTop  ? (cw.oy - pad) : -(r + pad)
                width: r * 2 + pad * 2
                height: r * 2 + pad * 2
                radius: r + pad
                color: "transparent"
                border.color: Theme.bgFrame
                border.width: pad
                antialiasing: true
            }
        }
    }

    CornerCutout { anchors { left: true; top: true }    isLeft: true;  isTop: true }
    CornerCutout { anchors { right: true; top: true }   isLeft: false; isTop: true }
    CornerCutout { anchors { left: true; bottom: true } isLeft: true;  isTop: false }
    CornerCutout { anchors { right: true; bottom: true } isLeft: false; isTop: false }
}
