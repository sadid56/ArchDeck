import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.OverlaySheet {
    id: sheet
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

    header: ColumnLayout {
        spacing: 2
        Kirigami.Heading {
            text: sheet.pkgName || sheet.pkgId
            level: 2
        }
        Controls.Label {
            text: "%1 • %2 (%3)".arg(sheet.source.toUpperCase()).arg(sheet.version).arg(sheet.repository)
            opacity: 0.7
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        implicitWidth: 560

        Controls.Label {
            text: sheet.description
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            visible: text.length > 0
        }

        Controls.Button {
            text: i18n("Open Upstream URL")
            icon.name: "internet-web-browser"
            visible: sheet.url.length > 0
            onClicked: Qt.openUrlExternally(sheet.url)
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Controls.Label {
            text: i18n("Dependencies (%1)", sheet.dependsOn.length)
            font.bold: true
            visible: sheet.dependsOn.length > 0
        }
        Controls.Label {
            text: sheet.dependsOn.join(", ")
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            opacity: 0.8
            visible: sheet.dependsOn.length > 0
        }

        Controls.Label {
            text: i18n("Required By (%1)", sheet.requiredBy.length)
            font.bold: true
            visible: sheet.requiredBy.length > 0
        }
        Controls.Label {
            text: sheet.requiredBy.join(", ")
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            opacity: 0.8
            visible: sheet.requiredBy.length > 0
        }

        Controls.Label {
            text: i18n("Installed Files (first %1)", sheet.installedFiles.length)
            font.bold: true
            visible: sheet.installedFiles.length > 0
        }
        Controls.TextArea {
            text: sheet.installedFiles.join("\n")
            readOnly: true
            font.family: "monospace"
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Layout.fillWidth: true
            Layout.preferredHeight: 160
            visible: sheet.installedFiles.length > 0
        }

        Controls.Label {
            text: i18n("AUR PKGBUILD")
            font.bold: true
            visible: sheet.pkgbuild.length > 0
        }
        Controls.TextArea {
            text: sheet.pkgbuild
            readOnly: true
            font.family: "monospace"
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Layout.fillWidth: true
            Layout.preferredHeight: 220
            visible: sheet.pkgbuild.length > 0
        }
    }
}
