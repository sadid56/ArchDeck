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
    property string iconName: "package-x-generic"
    property string description: ""
    property string repository: ""
    property string installation: ""
    property string sizeFormatted: "—"
    property bool installed: false
    property string url: ""
    property string author: ""
    property string lastUpdated: ""
    property int rating: -1
    property int downloads: -1
    property int comments: -1
    property string category: ""
    property string previewImage: ""
    property string fullDescription: ""
    property var dependsOn: []
    property var requiredBy: []
    property var installedFiles: []
    property string pkgbuild: ""

    title: pkgName || pkgId
    preferredWidth: 620
    preferredHeight: Math.min(540, Math.max(280, detailsColumn.implicitHeight + 110))
    standardButtons: Kirigami.Dialog.Close

    Controls.ScrollView {
        implicitWidth: 580
        implicitHeight: Math.min(440, Math.max(200, detailsColumn.implicitHeight + Kirigami.Units.largeSpacing * 2))
        contentWidth: availableWidth

        ColumnLayout {
            id: detailsColumn
            width: parent.width - Kirigami.Units.largeSpacing * 2
            x: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    source: dialog.iconName || "package-x-generic"
                    fallback: "package-x-generic"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                    Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Controls.Label {
                        text: "%1 • %2 (%3)".arg(dialog.source.toUpperCase()).arg(dialog.version).arg(dialog.repository || dialog.source)
                        opacity: 0.75
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    Controls.Label {
                        text: dialog.description
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        visible: text.length > 0
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 200
                radius: 8
                clip: true
                color: Kirigami.Theme.alternateBackgroundColor
                visible: dialog.previewImage.length > 0 && previewImg.status === Image.Ready

                Image {
                    id: previewImg
                    anchors.fill: parent
                    source: dialog.previewImage
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing * 2
                rowSpacing: Kirigami.Units.smallSpacing

                Controls.Label { text: i18n("Package ID:"); opacity: 0.65 }
                Controls.Label { text: dialog.pkgId; font.family: "monospace"; Layout.fillWidth: true; elide: Text.ElideMiddle }

                Controls.Label { text: i18n("Status:"); opacity: 0.65 }
                Controls.Label { text: dialog.installed ? i18n("Installed") : i18n("Available"); font.bold: true }

                Controls.Label { text: i18n("Author:"); opacity: 0.65; visible: dialog.author.length > 0 }
                Controls.Label { text: dialog.author; visible: dialog.author.length > 0 }

                Controls.Label { text: i18n("Category:"); opacity: 0.65; visible: dialog.category.length > 0 }
                Controls.Label { text: dialog.category; visible: dialog.category.length > 0 }

                Controls.Label { text: i18n("Rating:"); opacity: 0.65; visible: dialog.rating >= 0 }
                Controls.Label { text: i18n("%1% (%2 comments)", dialog.rating, Math.max(0, dialog.comments)); font.bold: true; visible: dialog.rating >= 0 }

                Controls.Label { text: i18n("Downloads:"); opacity: 0.65; visible: dialog.downloads >= 0 }
                Controls.Label { text: dialog.downloads.toLocaleString(); visible: dialog.downloads >= 0 }

                Controls.Label { text: i18n("Last Updated:"); opacity: 0.65; visible: dialog.lastUpdated.length > 0 }
                Controls.Label { text: dialog.lastUpdated; visible: dialog.lastUpdated.length > 0 }

                Controls.Label { text: i18n("Repository:"); opacity: 0.65; visible: dialog.repository.length > 0 }
                Controls.Label { text: dialog.repository; visible: dialog.repository.length > 0 }

                Controls.Label { text: i18n("Scope:"); opacity: 0.65; visible: dialog.installation.length > 0 }
                Controls.Label { text: dialog.installation; visible: dialog.installation.length > 0 }

                Controls.Label { text: i18n("Size:"); opacity: 0.65; visible: dialog.sizeFormatted.length > 0 && dialog.sizeFormatted !== "—" }
                Controls.Label { text: dialog.sizeFormatted; visible: dialog.sizeFormatted.length > 0 && dialog.sizeFormatted !== "—" }
            }

            Controls.Label {
                text: i18n("About")
                font.bold: true
                visible: dialog.fullDescription.length > 0
            }
            Controls.Label {
                text: dialog.fullDescription
                textFormat: Text.StyledText
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                opacity: 0.88
                onLinkActivated: (link) => Qt.openUrlExternally(link)
                visible: dialog.fullDescription.length > 0
            }

            Controls.Button {
                text: dialog.source === "kde_store" ? i18n("Open on KDE Store") : i18n("Open Upstream URL")
                icon.name: "internet-web-browser"
                visible: dialog.url.length > 0
                onClicked: Qt.openUrlExternally(dialog.url)
            }

            Kirigami.Separator {
                Layout.fillWidth: true
                visible: dialog.dependsOn.length > 0 || dialog.requiredBy.length > 0 || dialog.installedFiles.length > 0 || dialog.pkgbuild.length > 0
            }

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
