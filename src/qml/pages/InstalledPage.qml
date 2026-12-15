import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    implicitHeight: 0
    title: i18n("Installed (%1)", appController.installedModel.count)
    signal removeRequested(string pkgId, string source, string scope)
    signal detailsRequested(var pkg)

    Component.onCompleted: appController.refreshInstalled()

    actions: [
        Kirigami.Action {
            text: i18n("Refresh")
            icon.name: "view-refresh"
            onTriggered: appController.refreshInstalled()
        }
    ]

    header: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            Kirigami.SearchField {
                id: filterField
                Layout.fillWidth: true
                placeholderText: i18n("Filter installed packages...")
                onTextChanged: filterDebounce.restart()
            }
            Timer {
                id: filterDebounce
                interval: 150
                onTriggered: appController.installedModel.filterText = filterField.text
            }
        }
        SourceFilterBar {
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            selectedSource: appController.installedModel.sourceFilter
            onSelectedSourceChanged: appController.installedModel.sourceFilter = selectedSource
        }
    }

    ListView {
        id: listView
        model: appController.installedModel
        spacing: Kirigami.Units.smallSpacing
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Controls.BusyIndicator {
            anchors.centerIn: parent
            running: appController.busy
            visible: running
        }

        delegate: PackageCard {
            required property var model
            required property int index
            width: listView.width - Kirigami.Units.largeSpacing * 2
            pkgId: model.pkgId
            name: model.name
            version: model.version
            description: model.installation ? model.repository + " (" + model.installation + ")  " + model.description : model.description
            source: model.source
            iconName: model.iconName
            repository: model.repository
            sizeFormatted: model.sizeFormatted
            installed: true
            onRemoveClicked: page.removeRequested(model.pkgId, model.source, model.installation)
            onDetailsRequested: page.detailsRequested(appController.installedModel.get(index))
        }
    }
}
