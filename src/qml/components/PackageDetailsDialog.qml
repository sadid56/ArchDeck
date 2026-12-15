import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: dialog
    property string pkgId: ""
    property string pkgName: ""
    property string version: ""
    property string source: ""
    property string description: ""
    property string repository: ""
    property string url: ""
    property var dependsOn: []
    property var requiredBy: []
    property var installedFiles: []
    property string pkgbuild: ""

    title: pkgName || pkgId
    preferredWidth: 620
    preferredHeight: 520
    standardButtons: Kirigami.Dialog.Close

    Controls.ScrollView {
        implicitWidth: 580
        implicitHeight: 440
        contentWidth: availableWidth

        ColumnLayout {
            width: parent.width - Kirigami.Units.largeSpacing * 2
            x: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            Controls.Label {
                text: "%1 • %2 (%3)".arg(dialog.source.toUpperCase()).arg(dialog.version).arg(dialog.repository)
                opacity: 0.7
            }

            Controls.Label {
                text: dialog.description
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                visible: text.length > 0
            }

            Controls.Button {
                text: i18n("Open Upstream URL")
                icon.name: "internet-web-browser"
                visible: dialog.url.length > 0
                onClicked: Qt.openUrlExternally(dialog.url)
            }

            Kirigami.Separator { Layout.fillWidth: true }

            Controls.Label {
                text: i18n("Dependencies (%1)", dialog.dependsOn.length)
                font.bold: true
                visible: dialog.dependsOn.length > 0
            }
            Controls.Label {
                text: dialog.dependsOn.join(", ")
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                opacity: 0.8
                visible: dialog.dependsOn.length > 0
            }

            Controls.Label {
                text: i18n("Required By (%1)", dialog.requiredBy.length)
                font.bold: true
                visible: dialog.requiredBy.length > 0
            }
            Controls.Label {
                text: dialog.requiredBy.join(", ")
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                opacity: 0.8
                visible: dialog.requiredBy.length > 0
            }

            Controls.Label {
                text: i18n("Installed Files (first %1)", dialog.installedFiles.length)
                font.bold: true
                visible: dialog.installedFiles.length > 0
            }
            Controls.TextArea {
                text: dialog.installedFiles.join("\n")
                readOnly: true
                font.family: "monospace"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.fillWidth: true
                Layout.preferredHeight: 160
                visible: dialog.installedFiles.length > 0
            }

            Controls.Label {
                text: i18n("AUR PKGBUILD")
                font.bold: true
                visible: dialog.pkgbuild.length > 0
            }
            Controls.TextArea {
                text: dialog.pkgbuild
                readOnly: true
                font.family: "monospace"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                visible: dialog.pkgbuild.length > 0
            }
        }
    }
}
