import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.AbstractCard {
    id: card

    required property string pkgId
    required property string name
    required property string version
    property string newVersion: ""
    property string description: ""
    required property string source
    property string iconName: "package-x-generic"
    property string repository: ""
    property string sizeFormatted: "—"
    property bool installed: false
    property bool actionAvailable: true
    property string actionText: ""
    property bool hasUpdate: false

    signal installClicked()
    signal removeClicked()
    signal detailsRequested()

    showClickFeedback: true
    onClicked: detailsRequested()
    background: Rectangle {
        radius: 10
        color: hoverHandler.hovered
               ? Qt.rgba(Kirigami.Theme.alternateBackgroundColor.r,
                         Kirigami.Theme.alternateBackgroundColor.g,
                         Kirigami.Theme.alternateBackgroundColor.b, 0.85)
               : Qt.rgba(Kirigami.Theme.alternateBackgroundColor.r,
                         Kirigami.Theme.alternateBackgroundColor.g,
                         Kirigami.Theme.alternateBackgroundColor.b, 0.55)
        border.width: 1
        border.color: hoverHandler.hovered
                      ? Qt.rgba(Kirigami.Theme.highlightColor.r,
                                Kirigami.Theme.highlightColor.g,
                                Kirigami.Theme.highlightColor.b, 0.65)
                      : Qt.rgba(Kirigami.Theme.textColor.r,
                                Kirigami.Theme.textColor.g,
                                Kirigami.Theme.textColor.b, 0.16)

        Behavior on border.color { ColorAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 120 } }

        HoverHandler {
            id: hoverHandler
        }
    }

    padding: Kirigami.Units.mediumSpacing
    contentItem: ColumnLayout {
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.mediumSpacing

            Kirigami.Icon {
                source: card.iconName || "package-x-generic"
                fallback: "package-x-generic"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Controls.Label {
                        text: card.name
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        color: Qt.rgba(Kirigami.Theme.highlightColor.r,
                                       Kirigami.Theme.highlightColor.g,
                                       Kirigami.Theme.highlightColor.b, 0.16)
                        border.color: Qt.rgba(Kirigami.Theme.highlightColor.r,
                                              Kirigami.Theme.highlightColor.g,
                                              Kirigami.Theme.highlightColor.b, 0.35)
                        border.width: 1
                        radius: 5
                        implicitWidth: sourceLabel.implicitWidth + 10
                        implicitHeight: sourceLabel.implicitHeight + 4
                        Controls.Label {
                            id: sourceLabel
                            anchors.centerIn: parent
                            text: card.source.toUpperCase()
                            color: Kirigami.Theme.highlightColor
                            font.pointSize: Kirigami.Theme.smallFont.pointSize - 1
                            font.bold: true
                        }
                    }
                }

                Controls.Label {
                    text: card.hasUpdate && card.newVersion
                          ? card.version + " → " + card.newVersion
                          : card.version
                    opacity: 0.65
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        Controls.Label {
            text: card.description || card.repository
            opacity: 0.78
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.fillHeight: true
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            visible: text.length > 0
        }

        Item { Layout.fillHeight: true; visible: !(card.description || card.repository) }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Controls.Label {
                text: card.sizeFormatted
                opacity: 0.6
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                visible: card.sizeFormatted !== "—"
            }

            Item { Layout.fillWidth: true }

            Controls.Button {
                text: card.actionText || (card.hasUpdate ? i18n("Update") : (card.installed ? i18n("Remove") : i18n("Install")))
                icon.name: card.hasUpdate ? "system-software-update" : (card.installed ? "edit-delete" : "download")
                highlighted: !card.installed || card.hasUpdate
                enabled: card.actionAvailable && !appController.shellRunner.running
                onClicked: {
                    if (card.installed && !card.hasUpdate) {
                        card.removeClicked()
                    } else {
                        card.installClicked()
                    }
                }
            }
        }
    }
}
