// One workspace in the strip: a scaled-down live render of that workspace,
// with rounded corners. Click to switch; drop a window on it to move it there.
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWinComponents

Item {
    id: thumb

    required property QtObject desktop
    required property int index
    required property real screenWidth
    required property real screenHeight

    readonly property bool current: KWinComponents.Workspace.currentDesktop === desktop
    readonly property real radius: Kirigami.Units.cornerRadius * 2

    Item {
        id: content
        anchors.fill: parent
        visible: false
        layer.enabled: true

        // Render the workspace at full size, then scale it down.
        Item {
            width: thumb.screenWidth
            height: thumb.screenHeight
            scale: thumb.width / thumb.screenWidth
            transformOrigin: Item.TopLeft

            Repeater {
                model: KWinComponents.WindowFilterModel {
                    activity: KWinComponents.Workspace.currentActivity
                    desktop: thumb.desktop
                    screenName: targetScreen.name
                    windowModel: KWinComponents.WindowModel {}
                    windowType: ~KWinComponents.WindowFilterModel.Dock &
                                ~KWinComponents.WindowFilterModel.Notification &
                                ~KWinComponents.WindowFilterModel.CriticalNotification
                }
                KWinComponents.WindowThumbnail {
                    wId: model.window.internalId
                    x: model.window.x - targetScreen.geometry.x
                    y: model.window.y - targetScreen.geometry.y
                    z: model.window.stackingOrder
                    width: model.window.width
                    height: model.window.height
                    visible: !model.window.minimized
                }
            }
        }
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: thumb.radius
        visible: false
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        source: content
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }

    // Highlight ring for the current workspace / drop target.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -border.width - 1
        radius: thumb.radius + border.width + 1
        color: "transparent"
        border.width: 3
        border.color: Kirigami.Theme.highlightColor
        visible: thumb.current || drop.containsDrag
        opacity: drop.containsDrag ? 0.6 : 1
    }

    HoverHandler { id: hover }
    scale: hover.hovered && !thumb.current ? 1.04 : 1
    Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration } }

    TapHandler {
        onTapped: KWinComponents.Workspace.currentDesktop = thumb.desktop
    }

    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["kwin-window"]
        onDropped: drag => {
            drag.accept();
            // WindowHeap sets Drag.source to the KWin window itself.
            drag.source.desktops = [thumb.desktop];
        }
    }
}
