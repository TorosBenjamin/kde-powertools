// SPDX-License-Identifier: GPL-2.0-or-later
//
// Replacement for KDE's "Switch Display" OSD, modelled on the layout and
// keyboard handling of kscreen's osd/qml/OsdSelector.qml (GPL-2.0-or-later):
// a row of large icon buttons in a Plasma dialog frame.
//
// The stock OSD cannot be reused -- kscreen's common/osdaction.cpp
// applyAction() begins `if (outputs.size() != 2) return nullptr;`, so with more
// than two outputs it renders and then silently does nothing. Its D-Bus
// interface exposes no signal to hook, so the chooser is rebuilt rather than
// driven.
//
// __ACTIONS__ and __CURRENT__ are substituted by display-layout at runtime.
// Selection is reported through the exit code: 10 + index, 0 = cancelled.

import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import org.kde.ksvg as KSvg
import org.kde.plasma.components as PC
import org.kde.kirigami as Kirigami

Window {
    id: win

    property var actions: __ACTIONS__
    property int current: __CURRENT__

    function choose(i) { Qt.exit(10 + i); }
    function step(d) { current = (current + d + actions.length) % actions.length; }

    visible: true
    color: "transparent"
    title: "Display layout"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Dialog
    width: frame.implicitWidth
    height: frame.implicitHeight
    onClosing: Qt.exit(0)
    Component.onCompleted: requestActivate()

    KSvg.FrameSvgItem {
        id: frame
        anchors.fill: parent
        imagePath: "dialogs/background"
        implicitWidth: content.implicitWidth + margins.left + margins.right
        implicitHeight: content.implicitHeight + margins.top + margins.bottom

        FocusScope {
            anchors.fill: parent
            focus: true

            Keys.onLeftPressed: win.step(-1)
            Keys.onRightPressed: win.step(1)
            Keys.onReturnPressed: win.choose(win.current)
            Keys.onEnterPressed: win.choose(win.current)
            Keys.onEscapePressed: Qt.exit(0)

            ColumnLayout {
                id: content
                anchors.centerIn: parent
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.largeSpacing

                    Repeater {
                        model: win.actions

                        PC.Button {
                            required property int index
                            required property var modelData

                            Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                            Layout.preferredHeight: Kirigami.Units.gridUnit * 7

                            display: PC.Button.IconOnly
                            icon.name: modelData.icon
                            icon.width: Kirigami.Units.iconSizes.huge
                            icon.height: Kirigami.Units.iconSizes.huge
                            checkable: true
                            checked: index === win.current

                            onHoveredChanged: if (hovered) win.current = index
                            onClicked: win.choose(index)
                        }
                    }
                }

                PC.Label {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 34
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: win.actions[win.current].label
                }
            }
        }
    }
}
