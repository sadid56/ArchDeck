import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: i18n("Activity History (%1)", appController.errorLogModel.count)

    actions: [
        Kirigami.Action {
            text: i18n("Clear Logs")
            icon.name: "edit-clear"
            enabled: appController.errorLogModel.count > 0
            onTriggered: appController.errorLogModel.clear()
        }
    ]

    ListView {
        id: listView
        model: appController.errorLogModel
        spacing: Kirigami.Units.mediumSpacing
        topMargin: Kirigami.Units.largeSpacing
        bottomMargin: Kirigami.Units.largeSpacing * 2
        clip: true

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            visible: listView.count === 0
            icon.name: "view-history"
            text: i18n("No transactions recorded")
            explanation: i18n("Package installs, removals, updates, and maintenance errors will appear here.")
        }

        delegate: Item {
            id: delegateRoot
            required property var model
            width: listView.width
            height: logCard.implicitHeight

            Kirigami.AbstractCard {
                id: logCard
                anchors {
                    left: parent.left
                    right: parent.right
                    leftMargin: Kirigami.Units.largeSpacing * 1.5
                    rightMargin: Kirigami.Units.largeSpacing * 1.5
                }
                padding: Kirigami.Units.largeSpacing
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing

                    Kirigami.Icon {
                        source: "dialog-information"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            Controls.Label {
                                text: delegateRoot.model.source
                                font.bold: true
                            }
                            Item { Layout.fillWidth: true }
                            Controls.Label {
                                text: delegateRoot.model.timestamp
                                opacity: 0.6
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }
                        }
                        Controls.Label {
                            text: delegateRoot.model.message
                            opacity: 0.85
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }
}
