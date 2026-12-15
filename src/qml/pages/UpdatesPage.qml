import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    title: i18n("Updates (%1)", appController.updatesModel.count)

    Component.onCompleted: {
        appController.checkUpdates()
        appController.fetchArchNews()
        appController.checkSelfUpdate()
    }

    header: Kirigami.InlineMessage {
        visible: appController.archNews.length > 0
        type: Kirigami.MessageType.Information
        text: appController.archNews.length > 0
              ? i18n("Latest Arch News: %1", appController.archNews[0].title)
              : ""
        actions: [
            Kirigami.Action {
                text: i18n("Read News")
                icon.name: "internet-web-browser"
                onTriggered: {
                    appController.settings.markNewsAsRead(appController.archNews[0].link)
                    Qt.openUrlExternally(appController.archNews[0].link)
                }
            }
        ]
    }

    actions: [
        Kirigami.Action {
            text: i18n("Check Updates")
            icon.name: "view-refresh"
            onTriggered: appController.checkUpdates()
        },
        Kirigami.Action {
            text: i18n("Review Arch system upgrade")
            icon.name: "system-software-update"
            enabled: !appController.shellRunner.running
            onTriggered: appController.updateSource("pacman", "", "")
        }
    ]

    footer: Controls.Label { text: appController.updateStatus.join("  •  "); wrapMode: Text.Wrap }

    ListView {
        id: listView
        model: appController.updatesModel
        spacing: Kirigami.Units.smallSpacing
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            visible: listView.count === 0 && !appController.busy
            icon.name: "checkmark"
            text: i18n("No updates listed")
            explanation: appController.updateStatus.join("\n")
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
            newVersion: model.newVersion
            description: model.installation ? model.repository + " (" + model.installation + ")  " + model.description : model.description
            source: model.source
            iconName: model.iconName
            repository: model.repository
            installed: true
            hasUpdate: true
            actionText: source === "pacman" ? i18n("Review Arch upgrade") : source === "aur" ? i18n("Review AUR upgrades") : i18n("Review update")
            onInstallClicked: appController.updateSource(source, pkgId, model.installation)
        }
    }
}
