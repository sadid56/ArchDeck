import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    implicitHeight: 0
    title: i18n("KDE Plasma Widgets (%1)", appController.widgetsModel.count)
    signal detailsRequested(var pkg)

    Component.onCompleted: appController.searchWidgets("", false)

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
            onTriggered: appController.searchWidgets(widgetSearch.text, false)
        }
    ]

    header: RowLayout {
        id: headerRow
        width: parent.width
        spacing: Kirigami.Units.smallSpacing
        readonly property int controlHeight: Math.max(widgetSearch.implicitHeight, widgetFilter.implicitHeight)

        Item { width: Kirigami.Units.largeSpacing - parent.spacing }

        Kirigami.SearchField {
            id: widgetSearch
            Layout.fillWidth: true
            Layout.minimumWidth: 200
            Layout.preferredHeight: headerRow.controlHeight
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            Layout.alignment: Qt.AlignVCenter
            placeholderText: i18n("Search KDE Store & installed widgets...")
            background: Rectangle {
                radius: Kirigami.Units.cornerRadius
                Kirigami.Theme.colorSet: Kirigami.Theme.View
                color: Kirigami.Theme.backgroundColor
                border.width: 1
                border.color: widgetSearch.activeFocus
                              ? Kirigami.Theme.highlightColor
                              : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.28)
            }
            onTextChanged: widgetDebounce.restart()
            onAccepted: {
                widgetDebounce.stop()
                appController.searchWidgets(text, false)
            }
        }
        Timer {
            id: widgetDebounce
            interval: 300
            onTriggered: appController.searchWidgets(widgetSearch.text, false)
        }

        Controls.ComboBox {
            id: widgetFilter
            Layout.preferredHeight: headerRow.controlHeight
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            Layout.alignment: Qt.AlignVCenter
            model: [
                { id: "all", label: i18n("All") },
                { id: "kde_store", label: i18n("KDE Store") },
                { id: "kde_widget", label: i18n("Installed") }
            ]
            textRole: "label"
            valueRole: "id"
            implicitWidth: Math.max(130, implicitContentWidth + leftPadding + rightPadding + indicator.width + Kirigami.Units.largeSpacing)
            onActivated: appController.widgetsModel.sourceFilter = model[currentIndex].id
        }

        Item { width: Kirigami.Units.largeSpacing - parent.spacing }
    }

    GridView {
        id: listView
        model: appController.widgetsModel
        readonly property int cols: width >= 800 ? 3 : (width >= 520 ? 2 : 1)
        leftMargin: Kirigami.Units.largeSpacing
        rightMargin: Kirigami.Units.largeSpacing
        topMargin: Kirigami.Units.smallSpacing
        bottomMargin: Kirigami.Units.largeSpacing * 2
        cellWidth: Math.floor((width - leftMargin - rightMargin) / cols)
        cellHeight: 136
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        onContentYChanged: {
            if (contentHeight > height && contentY + height >= contentHeight - 250) {
                if (appController.widgetsHasMore && !appController.widgetsLoadingMore) {
                    appController.searchWidgets(widgetSearch.text, true)
                }
            }
        }

        Controls.BusyIndicator {
            anchors.centerIn: parent
            running: appController.widgetsLoadingMore && listView.count === 0
            visible: running
        }

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            visible: listView.count === 0 && !appController.widgetsLoadingMore
            icon.name: "plasma"
            text: i18n("No widgets found")
            explanation: i18n("Try a different search query or click Refresh to reload KDE Store widgets.")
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
                description: delegateRoot.model.description
                source: delegateRoot.model.source
                iconName: delegateRoot.model.iconName
                repository: delegateRoot.model.repository
                installed: delegateRoot.model.installed
                actionAvailable: delegateRoot.model.source === "kde_store"
                                 ? (delegateRoot.model.url && delegateRoot.model.url.length > 0 && !delegateRoot.model.installed)
                                 : (delegateRoot.model.repository === "User widget")
                actionText: delegateRoot.model.source === "kde_store"
                            ? (delegateRoot.model.installed ? i18n("Installed") : i18n("Install"))
                            : (actionAvailable ? i18n("Remove") : i18n("System widget"))
                onInstallClicked: appController.installStoreWidget(delegateRoot.model.url, delegateRoot.model.name)
                onRemoveClicked: { page.pendingWidget = delegateRoot.model.pkgId; removeDialog.open() }
                onDetailsRequested: page.detailsRequested(appController.widgetsModel.get(delegateRoot.index))
            }
        }
    }

    footer: Controls.BusyIndicator {
        visible: appController.widgetsLoadingMore && listView.count > 0
        running: visible
        implicitHeight: visible ? 36 : 0
    }
}
