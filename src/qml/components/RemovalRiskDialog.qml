import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.PromptDialog {
    id: dialog
    property string packageId: ""
    property string source: ""
    property var requiredByList: []

    signal confirmed()

    title: i18n("Remove %1?", packageId)
    subtitle: requiredByList.length > 0
              ? i18n("Warning: %1 package(s) depend on %2: %3", requiredByList.length, packageId, requiredByList.join(", "))
              : i18n("This will remove %1 (%2) and its unused dependencies.", packageId, source)

    standardButtons: Kirigami.Dialog.Cancel
    customFooterActions: [
        Kirigami.Action {
            text: i18n("Remove Package")
            icon.name: "edit-delete"
            onTriggered: {
                dialog.close()
                dialog.confirmed()
            }
        }
    ]
}
