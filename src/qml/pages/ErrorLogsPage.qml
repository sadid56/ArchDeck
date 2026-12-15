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
        spacing: Kirigami.Units.smallSpacing

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            visible: listView.count === 0
            icon.name: "checkmark"
            text: i18n("No transactions recorded")
        }

        delegate: Kirigami.AbstractCard {
            width: listView.width - Kirigami.Units.largeSpacing * 2
            contentItem: ColumnLayout {
                spacing: 4
                RowLayout {
                    Controls.Label {
                        text: model.source
                        font.bold: true
                    }
                    Item { Layout.fillWidth: true }
                    Controls.Label {
                        text: model.timestamp
                        opacity: 0.65
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }
                Controls.Label {
                    text: model.message
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
