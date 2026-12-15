import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    title: i18n("Explore Packages")
    signal removeRequested(string pkgId, string source, string scope)
    signal detailsRequested(var pkg)

    header: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Kirigami.SearchField {
                id: searchField
                Layout.fillWidth: true
                placeholderText: i18n("Search Pacman, AUR, Flatpak, Snap...")
                onAccepted: appController.searchPackages(text)
            }
            Controls.Button {
                text: i18n("Search")
                icon.name: "system-search"
                enabled: !appController.busy && searchField.text.trim().length > 0
                onClicked: appController.searchPackages(searchField.text)
            }
        }
        SourceFilterBar {
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            selectedSource: appController.exploreModel.sourceFilter
            onSelectedSourceChanged: appController.exploreModel.sourceFilter = selectedSource
        }
    }

    ListView {
        id: listView
        model: appController.exploreModel
        spacing: Kirigami.Units.smallSpacing
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            visible: listView.count === 0 && !appController.busy
            icon.name: "system-search"
            text: i18n("Search for packages across all sources")
            explanation: i18n("Type a package name above and press Enter.")
        }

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
            installed: model.installed
            onInstallClicked: appController.installPackage(model.pkgId, model.source, model.repository, model.installation)
            onRemoveClicked: page.removeRequested(model.pkgId, model.source, model.installation)
            onDetailsRequested: page.detailsRequested(appController.exploreModel.get(index))
        }
    }
}
