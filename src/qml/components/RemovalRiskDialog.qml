import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: dialog
    property string packageId: ""
    property string source: ""
    property var requiredByList: []

    signal confirmed()

    title: i18n("Remove %1?", packageId)
    preferredWidth: 460
    maximumWidth: 500
    padding: Kirigami.Units.largeSpacing

    ColumnLayout {
        spacing: Kirigami.Units.mediumSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: dialog.requiredByList.length > 0
            type: Kirigami.MessageType.Warning
            text: i18n("<b>Warning: %1 package(s) depend on %2.</b><br/>Removing it may break: %3",
                       dialog.requiredByList.length,
                       dialog.packageId,
                       dialog.requiredByList.join(", "))
        }

        Controls.Label {
            Layout.fillWidth: true
            visible: dialog.requiredByList.length === 0
            wrapMode: Text.WordWrap
            text: i18n("Are you sure you want to remove %1 from %2?", dialog.packageId, dialog.source)
        }
    }

    standardButtons: Kirigami.Dialog.Cancel
    customFooterActions: [
        Kirigami.Action {
            text: dialog.requiredByList.length > 0 ? i18n("Remove Anyway") : i18n("Remove Package")
            icon.name: "edit-delete"
            onTriggered: {
                dialog.close()
                dialog.confirmed()
            }
        }
    ]
}
