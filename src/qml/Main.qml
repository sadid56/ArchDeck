import QtQuick
import "pages"
import "components"
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    title: i18n("ArchDeck")
    width: 1180
    height: 760
    minimumWidth: 880
    minimumHeight: 580
    visible: !(typeof startInTray !== "undefined" && startInTray)
    color: "transparent"

    background: Rectangle {
        color: Qt.rgba(
            Kirigami.Theme.backgroundColor.r,
            Kirigami.Theme.backgroundColor.g,
            Kirigami.Theme.backgroundColor.b,
            0.80
        )
    }

    property int currentPageIndex: 0
    property string pendingScope: ""
    property string pendingRemoveId: ""
    property string pendingRemoveSource: ""
    property var pendingRequiredBy: []

    function requestRemove(pkgId, source, scope) {
        pendingScope = scope
        pendingRemoveId = pkgId
        pendingRemoveSource = source
        pendingRequiredBy = appController.getRequiredBy(pkgId, source)
        removalDialog.open()
    }

    function openDetails(pkg) {
        const extra = appController.getPackageDetails(pkg.pkgId, pkg.source)
        detailsSheet.pkgId = pkg.pkgId
        detailsSheet.pkgName = pkg.name
        detailsSheet.version = pkg.version
        detailsSheet.source = pkg.source
        detailsSheet.description = pkg.description || ""
        detailsSheet.repository = pkg.repository || ""
        detailsSheet.url = pkg.url || ""
        detailsSheet.dependsOn = extra.dependsOn || []
        detailsSheet.requiredBy = extra.requiredBy || []
        detailsSheet.installedFiles = extra.installedFiles || []
        detailsSheet.pkgbuild = pkg.source === "aur" ? i18n("Loading PKGBUILD...") : (extra.pkgbuild || "")
        detailsSheet.open()
        if (pkg.source === "aur") {
            appController.fetchAurPkgbuild(pkg.pkgId)
        }
    }

    function switchPage(index) {
        const pages = [explorePage, installedPage, updatesPage, localInstallerPage,
                       widgetsPage, maintenancePage, securityPage, errorLogsPage,
                       settingsPage, systemPage]
        if (index < 0 || index >= pages.length) return
        currentPageIndex = index
        pageStack.clear()
        pageStack.push(pages[index])
    }

    function openUpdatesPage() {
        switchPage(2)
    }

    Connections {
        target: appController
        function onToastRequested(message, isError) {
            root.showPassiveNotification(message, isError ? "long" : "short")
        }
        function onAurPkgbuildLoaded(pkgId, pkgbuild) {
            if (detailsSheet.pkgId === pkgId) {
                detailsSheet.pkgbuild = pkgbuild
            }
        }
    }

    onClosing: function(close) {
        if (appController.shellRunner.running) { close.accepted = false; return }
        if (appController.settings.minimizeToTray) {
            close.accepted = false
            root.hide()
        }
    }

    globalDrawer: Kirigami.GlobalDrawer {
        id: navDrawer
        isMenu: false
        modal: false
        width: 240
        collapsible: true

        background: Rectangle {
            color: Qt.rgba(
                Kirigami.Theme.alternateBackgroundColor.r,
                Kirigami.Theme.alternateBackgroundColor.g,
                Kirigami.Theme.alternateBackgroundColor.b,
                0.65
            )
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: Qt.rgba(
                    Kirigami.Theme.textColor.r,
                    Kirigami.Theme.textColor.g,
                    Kirigami.Theme.textColor.b,
                    0.18
                )
                opacity: 0.5
            }
        }

        header: Kirigami.AbstractApplicationHeader {
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    source: "archdeck"
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                }
                ColumnLayout {
                    spacing: 0
                    Kirigami.Heading {
                        text: i18n("ArchDeck")
                        level: 4
                    }
                    Controls.Label {
                        text: i18n("KDE Plasma • Arch Linux")
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        opacity: 0.7
                    }
                }
            }
        }

        actions: [
            Kirigami.Action {
                text: i18n("System")
                icon.name: "preferences-system"
                checked: root.currentPageIndex === 9
                onTriggered: root.switchPage(9)
            },
            Kirigami.Action {
                text: i18n("Explore")
                icon.name: "system-search"
                checked: root.currentPageIndex === 0
                onTriggered: root.switchPage(0)
            },
            Kirigami.Action {
                text: i18n("Installed")
                icon.name: "package-x-generic"
                checked: root.currentPageIndex === 1
                onTriggered: root.switchPage(1)
            },
            Kirigami.Action {
                text: i18n("Updates")
                icon.name: "system-software-update"
                checked: root.currentPageIndex === 2
                onTriggered: root.switchPage(2)
            },
            Kirigami.Action {
                text: i18n("Local Installer")
                icon.name: "document-open"
                checked: root.currentPageIndex === 3
                onTriggered: root.switchPage(3)
            },
            Kirigami.Action {
                text: i18n("KDE Widgets")
                icon.name: "plasma"
                checked: root.currentPageIndex === 4
                onTriggered: root.switchPage(4)
            },
            Kirigami.Action {
                text: i18n("Maintenance")
                icon.name: "tools-wizard"
                checked: root.currentPageIndex === 5
                onTriggered: root.switchPage(5)
            },
            Kirigami.Action {
                text: i18n("Security")
                icon.name: "security-high"
                checked: root.currentPageIndex === 6
                onTriggered: root.switchPage(6)
            },
            Kirigami.Action {
                text: i18n("Activity History")
                icon.name: "dialog-warning"
                checked: root.currentPageIndex === 7
                onTriggered: root.switchPage(7)
            },
            Kirigami.Action {
                text: i18n("Settings")
                icon.name: "configure"
                checked: root.currentPageIndex === 8
                onTriggered: root.switchPage(8)
            }
        ]
    }

    pageStack.initialPage: explorePage

    Item {
        id: pagePool
        anchors.fill: parent
        visible: false

        ExplorePage {
            id: explorePage
            onRemoveRequested: (id, src, scope) => root.requestRemove(id, src, scope)
            onDetailsRequested: (pkg) => root.openDetails(pkg)
        }
        InstalledPage {
            id: installedPage
            onRemoveRequested: (id, src, scope) => root.requestRemove(id, src, scope)
            onDetailsRequested: (pkg) => root.openDetails(pkg)
        }
        SystemPage { id: systemPage }
        UpdatesPage { id: updatesPage }
        LocalInstallerPage { id: localInstallerPage }
        WidgetsPage { id: widgetsPage }
        MaintenancePage { id: maintenancePage }
        SecurityPage { id: securityPage }
        ErrorLogsPage { id: errorLogsPage }
        SettingsPage { id: settingsPage }
    }

    footer: LiveConsoleDrawer {
        id: consoleDrawer
    }

    RemovalRiskDialog {
        id: removalDialog
        packageId: root.pendingRemoveId
        source: root.pendingRemoveSource
        requiredByList: root.pendingRequiredBy
        onConfirmed: appController.removePackage(root.pendingRemoveId, root.pendingRemoveSource, root.pendingScope)
    }

    PackageDetailsDialog {
        id: detailsSheet
    }
}
