import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    title: i18n("KDE Plasma Widgets (%1)", appController.widgetsModel.count)

    Component.onCompleted: appController.refreshWidgets()

    property string pendingWidget
    Controls.Dialog {
        id: removeDialog
        modal: true
        title: i18n("Remove widget %1?", page.pendingWidget)
        standardButtons: Controls.Dialog.Ok | Controls.Dialog.Cancel
        onAccepted: appController.removeWidget(page.pendingWidget)
    }
    FileDialog {
        id: widgetDialog
        title: i18n("Install .plasmoid Widget")
        nameFilters: [i18n("Plasma Widgets (*.plasmoid)")]
        onAccepted: appController.installLocalFile(selectedFile)
    }

    actions: [
        Kirigami.Action {
            text: i18n("Install .plasmoid")
            icon.name: "list-add"
            onTriggered: widgetDialog.open()
        },
        Kirigami.Action {
            text: i18n("Refresh")
            icon.name: "view-refresh"
            onTriggered: appController.refreshWidgets()
        }
    ]

    ListView {
        id: listView
        model: appController.widgetsModel
        spacing: Kirigami.Units.smallSpacing
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        delegate: PackageCard {
            required property var model
            required property int index
            width: listView.width - Kirigami.Units.largeSpacing * 2
            pkgId: model.pkgId
            name: model.name
            version: model.version
            description: model.description
            source: model.source
            iconName: model.iconName
            repository: model.repository
            installed: true
            actionAvailable: repository === "User widget"
            actionText: actionAvailable ? i18n("Remove") : i18n("System widget")
            onRemoveClicked: { page.pendingWidget = pkgId; removeDialog.open() }
        }
    }
}
