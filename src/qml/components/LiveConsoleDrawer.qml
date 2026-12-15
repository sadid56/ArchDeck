import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: drawer
    property bool expanded: false
    property string logBuffer: ""

    implicitHeight: expanded ? 220 : 38
    color: Kirigami.Theme.alternateBackgroundColor
    border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    border.width: 1

    Behavior on implicitHeight {
        NumberAnimation { duration: 150 }
    }

    Connections {
        target: appController.shellRunner
        function onTaskStarted(taskLabel) {
            drawer.expanded = true
            drawer.logBuffer += "\n=== " + taskLabel + " ===\n"
        }
        function onOutputLine(line, isError) {
            const next = drawer.logBuffer + (isError ? "[ERR] " : "") + line + "\n"
            drawer.logBuffer = next.length > 50000 ? next.slice(next.length - 40000) : next
            logScroll.Controls.ScrollBar.vertical.position = 1.0 - logScroll.Controls.ScrollBar.vertical.size
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                source: appController.shellRunner.running ? "system-run" : "utilities-terminal"
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
            }

            Controls.Label {
                text: appController.shellRunner.running
                      ? i18n("Running: %1", appController.shellRunner.currentTask)
                      : i18n("Console Output")
                font.bold: appController.shellRunner.running
                Layout.fillWidth: true
            }

            Controls.Button {
                text: i18n("Clear")
                flat: true
                visible: drawer.expanded && drawer.logBuffer.length > 0
                onClicked: drawer.logBuffer = ""
            }

            Controls.ToolButton {
                icon.name: drawer.expanded ? "arrow-down" : "arrow-up"
                onClicked: drawer.expanded = !drawer.expanded
            }
        }

        Controls.ScrollView {
            id: logScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: drawer.expanded

            Controls.TextArea {
                text: drawer.logBuffer
                readOnly: true
                font.family: "monospace"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                wrapMode: TextEdit.Wrap
                background: Rectangle {
                    color: Kirigami.Theme.backgroundColor
                }
            }
        }
    }
}
