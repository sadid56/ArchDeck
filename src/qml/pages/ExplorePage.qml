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

    Component.onCompleted: appController.searchPackages("")

    header: RowLayout {
        id: headerRow
        width: parent.width
        spacing: Kirigami.Units.smallSpacing
        readonly property int controlHeight: Math.max(searchField.implicitHeight, sourceBar.implicitHeight)

        Item { width: Kirigami.Units.largeSpacing - parent.spacing }

        Kirigami.SearchField {
            id: searchField
            Layout.fillWidth: true
            Layout.minimumWidth: 200
            Layout.preferredHeight: headerRow.controlHeight
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            Layout.alignment: Qt.AlignVCenter
            placeholderText: i18n("Search Pacman, AUR, Flatpak...")
            background: Rectangle {
                radius: Kirigami.Units.cornerRadius
                Kirigami.Theme.colorSet: Kirigami.Theme.View
                color: Kirigami.Theme.backgroundColor
                border.width: 1
                border.color: searchField.activeFocus
                              ? Kirigami.Theme.highlightColor
                              : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.28)
            }
            onTextChanged: searchDebounce.restart()
            onAccepted: {
                searchDebounce.stop()
                appController.searchPackages(text)
            }
        }
        Timer {
            id: searchDebounce
            interval: 300
            onTriggered: appController.searchPackages(searchField.text)
        }
        SourceFilterBar {
            id: sourceBar
            Layout.preferredHeight: headerRow.controlHeight
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            Layout.alignment: Qt.AlignVCenter
            selectedSource: appController.exploreModel.sourceFilter
            onSelectedSourceChanged: appController.exploreModel.sourceFilter = selectedSource
        }

        Item { width: Kirigami.Units.largeSpacing - parent.spacing }
    }

    GridView {
        id: listView
        model: appController.exploreModel
        readonly property int cols: width >= 800 ? 3 : (width >= 520 ? 2 : 1)
        leftMargin: Kirigami.Units.largeSpacing
        rightMargin: Kirigami.Units.largeSpacing
        topMargin: Kirigami.Units.smallSpacing
        bottomMargin: Kirigami.Units.largeSpacing
        cellWidth: Math.floor((width - leftMargin - rightMargin) / cols)
        cellHeight: 136
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            visible: listView.count === 0 && !appController.busy
            icon.name: "system-search"
            text: appController.exploreModel.sourceFilter === "aur" && searchField.text.trim().length === 0
                  ? i18n("Search AUR packages")
                  : i18n("No packages found")
            explanation: appController.exploreModel.sourceFilter === "aur" && searchField.text.trim().length === 0
                         ? i18n("Type a package name above to search the Arch User Repository.")
                         : i18n("Try a different search query or source filter.")
        }

        Controls.BusyIndicator {
            anchors.centerIn: parent
            running: appController.busy
            visible: running
        }

        delegate: Item {
            id: delegateRoot
            required property var model
            required property int index
            width: listView.cellWidth
            height: listView.cellHeight

            PackageCard {
                id: card
                anchors {
                    fill: parent
                    margins: Kirigami.Units.smallSpacing
                }
                pkgId: delegateRoot.model.pkgId
                name: delegateRoot.model.name
                version: delegateRoot.model.version
                description: delegateRoot.model.installation ? delegateRoot.model.repository + " (" + delegateRoot.model.installation + ")  " + delegateRoot.model.description : delegateRoot.model.description
                source: delegateRoot.model.source
                iconName: delegateRoot.model.iconName
                repository: delegateRoot.model.repository
                sizeFormatted: delegateRoot.model.sizeFormatted
                installed: delegateRoot.model.installed
                onInstallClicked: appController.installPackage(delegateRoot.model.pkgId, delegateRoot.model.source, delegateRoot.model.repository, delegateRoot.model.installation)
                onRemoveClicked: page.removeRequested(delegateRoot.model.pkgId, delegateRoot.model.source, delegateRoot.model.installation)
                onDetailsRequested: page.detailsRequested(appController.exploreModel.get(delegateRoot.index))
            }
        }
    }
}
