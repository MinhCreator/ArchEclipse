import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.widgets.bar.islands

// Dock mode: one side island in its own edge-anchored layer surface, so its exclusive zone
// makes Hyprland retile around it. Inline mode draws the same island inside the bar (Bar.qml).
PanelWindow {
    id: root
    property string side: "right"
    readonly property bool isLeft: root.side === "left"

    readonly property string monitorName: {
        const hmon = Hyprland.monitorFor(screen);
        if (hmon && hmon.name)
            return hmon.name;
        return screen?.name ?? "unknown";
    }
    readonly property int panelWidth: Settings.panelWidthFor(root.side, root.monitorName)
    // shortcut: mirrors Bar.qml's inline x: 8; the reserved column includes this gap.
    readonly property int gap: 8
    // Headroom on the bar side of the window: kept empty so the width and reserved column stay
    // at the verified geometry, while the exclusive zone still stops at the body.
    readonly property int flare: Theme.radius
    // A concealed bar (SUPER+ALT+BACKSPACE, game-mode auto-hide) takes the dock with it.
    readonly property bool barHidden: ((BarState.barShown || {})[root.monitorName] === false)

    anchors {
        left: root.isLeft
        right: !root.isLeft
        top: true
        bottom: true
    }
    implicitWidth: root.gap + root.panelWidth + root.flare
    color: "transparent"
    // Only the body takes clicks; the flare headroom must pass them to the tiled window.
    mask: Region { item: dock }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusiveZone: root.panelWidth + root.gap
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    // Only in dock mode, only while open: unmapping is what releases the reserved column.
    visible: Settings.panelReserveFor(root.side) && root.shown && !root.barHidden

    // Open/close copies the inline pill: fold the clip to 0, then unmap (mapping is the zone).
    property bool shown: false
    property bool primed: false
    // Gated on the mode so the inline bar owns the island (and its Registry keys) otherwise.
    readonly property bool flag: Settings.panelReserveFor(root.side) && BarState.isOpenFor(root.side, root.monitorName)
    onFlagChanged: root.setShown(root.flag)
    Component.onCompleted: root.setShown(root.flag)
    property real openT: 0
    function setShown(open) {
        if (open) {
            closeTimer.stop();
            if (!primed)
                primed = true;
            else if (dockLoader.item && dockLoader.item["cancelPendingHide"] !== undefined)
                dockLoader.item.cancelPendingHide();
            shown = true;
            openT = 1;
        } else {
            if (!shown)
                return;
            openT = 0;
            closeTimer.restart();
        }
    }
    Timer {
        id: closeTimer
        interval: dockClip.expandDuration
        onTriggered: root.shown = false
    }

    Item {
        id: dock
        // Body matches the inline pill horizontally; vertically it starts below the bar's
        // exclusive zone (barHeight + 2*barMargin, 36px live).
        x: root.isLeft ? root.gap : root.flare
        y: Settings.barOrientation ? 0 : root.height - height
        width: root.panelWidth
        // shortcut: mirrors Bar.qml's inline height - 15; tune both together.
        height: Math.max(400, root.height - 15)

        IslandExpandClip {
            id: dockClip
            expand: root.openT
            contentHeight: dock.height
            x: 0
            width: dock.width
            anchors.top: Settings.barOrientation ? parent.top : undefined
            anchors.bottom: Settings.barOrientation ? undefined : parent.bottom
            Rectangle {
                anchors.fill: parent
                radius: Theme.radius
                color: Theme.surface
            }
            Loader {
                id: dockLoader
                x: 0
                y: Settings.barOrientation ? 0 : dockClip.height - dock.height
                width: dock.width
                height: dock.height
                // Stays alive across closes (widget scroll/state survive), but never while the
                // inline pill owns the panel — two islands would fight over the Registry keys.
                active: root.primed && Settings.panelReserveFor(root.side)
                asynchronous: false
                sourceComponent: root.isLeft ? leftPage : rightPage
            }
            Component {
                id: leftPage
                LeftIsland {
                    screenHeight: root.height
                    monitorName: root.monitorName
                    screen: root.screen
                    docked: true
                }
            }
            Component {
                id: rightPage
                RightIsland {
                    screenHeight: root.height
                    monitorName: root.monitorName
                    docked: true
                }
            }
        }
    }
}
