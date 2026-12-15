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
            onRemoveClicked: appController.removeWidget(model.pkgId)
        }
    }
}
