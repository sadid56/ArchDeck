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
        detailsSheet.iconName = pkg.iconName || "package-x-generic"
        detailsSheet.description = pkg.description || ""
        detailsSheet.repository = pkg.repository || ""
        detailsSheet.installation = pkg.installation || ""
        detailsSheet.sizeFormatted = pkg.sizeFormatted || "—"
        detailsSheet.installed = !!pkg.installed
        detailsSheet.url = extra.storeUrl || pkg.url || ""
        detailsSheet.author = extra.author || ""
        detailsSheet.lastUpdated = extra.lastUpdated || ""
        detailsSheet.rating = extra.rating ?? -1
        detailsSheet.downloads = extra.downloads ?? -1
        detailsSheet.comments = extra.comments ?? -1
        detailsSheet.category = extra.category || ""
        detailsSheet.previewImage = extra.previewImage || ""
        detailsSheet.fullDescription = extra.fullDescription || ""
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
                       settingsPage]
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

    globalDrawer: Kirigami.OverlayDrawer {
        id: navDrawer
        edge: Qt.LeftEdge
        modal: false
        width: 256
        drawerOpen: true
        topPadding: 0
        bottomPadding: 0
        leftPadding: 0
        rightPadding: 0

        background: Rectangle {
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            color: Qt.rgba(
                Kirigami.Theme.backgroundColor.r,
                Kirigami.Theme.backgroundColor.g,
                Kirigami.Theme.backgroundColor.b,
                0.72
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
                    0.12
                )
            }
        }

        contentItem: ColumnLayout {
            spacing: 0

            ListView {
                id: navList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                topMargin: Kirigami.Units.mediumSpacing
                bottomMargin: Kirigami.Units.largeSpacing
                spacing: 2
                Controls.ScrollBar.vertical: Controls.ScrollBar {}

                model: [
                    { title: i18n("Explore"), iconName: "system-search", pageIndex: 0, sectionName: i18n("Packages") },
                    { title: i18n("Installed"), iconName: "package-x-generic", pageIndex: 1, sectionName: i18n("Packages") },
                    { title: i18n("Updates"), iconName: "system-software-update", pageIndex: 2, sectionName: i18n("Packages") },
                    { title: i18n("Local Installer"), iconName: "document-open", pageIndex: 3, sectionName: i18n("Install & Extend") },
                    { title: i18n("KDE Widgets"), iconName: "plasma", pageIndex: 4, sectionName: i18n("Install & Extend") },
                    { title: i18n("Maintenance"), iconName: "tools-wizard", pageIndex: 5, sectionName: i18n("System & Maintenance") },
                    { title: i18n("Security"), iconName: "security-high", pageIndex: 6, sectionName: i18n("System & Maintenance") },
                    { title: i18n("Activity History"), iconName: "view-history", pageIndex: 7, sectionName: i18n("System & Maintenance") },
                    { title: i18n("Settings"), iconName: "configure", pageIndex: 8, sectionName: i18n("Preferences") }
                ]

                section.property: "sectionName"
                section.criteria: ViewSection.FullString
                section.delegate: Kirigami.ListSectionHeader {
                    required property string section
                    width: navList.width
                    text: section
                    leftPadding: Kirigami.Units.largeSpacing
                    rightPadding: Kirigami.Units.largeSpacing
                    topPadding: Kirigami.Units.largeSpacing
                    bottomPadding: Kirigami.Units.smallSpacing
                }

                delegate: Item {
                    required property var modelData
                    width: navList.width
                    height: navItem.implicitHeight + 4

                    Controls.ItemDelegate {
                        id: navItem
                        readonly property bool active: root.currentPageIndex === modelData.pageIndex
                        topPadding: Kirigami.Units.mediumSpacing
                        bottomPadding: Kirigami.Units.mediumSpacing
                        leftPadding: Kirigami.Units.mediumSpacing
                        rightPadding: Kirigami.Units.mediumSpacing
                        spacing: Kirigami.Units.mediumSpacing
                        anchors {
                            left: parent.left
                            right: parent.right
                            leftMargin: Kirigami.Units.smallSpacing
                            rightMargin: Kirigami.Units.smallSpacing
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData.title
                        icon.name: modelData.iconName
                        icon.color: active ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        palette.buttonText: active ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        palette.text: active ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        palette.windowText: active ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        background: Rectangle {
                            radius: Kirigami.Units.cornerRadius
                            color: navItem.active
                                   ? Kirigami.Theme.highlightColor
                                   : (navItem.hovered
                                      ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.22)
                                      : "transparent")
                            border.width: !navItem.active && navItem.hovered ? 1 : 0
                            border.color: Kirigami.Theme.highlightColor
                        }
                        onClicked: root.switchPage(modelData.pageIndex)
                    }
                }
            }
        }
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
        UpdatesPage { id: updatesPage }
        LocalInstallerPage { id: localInstallerPage }
        WidgetsPage {
            id: widgetsPage
            onDetailsRequested: (pkg) => root.openDetails(pkg)
        }
        MaintenancePage { id: maintenancePage }
        SecurityPage { id: securityPage }
        ErrorLogsPage { id: errorLogsPage }
        SettingsPage { id: settingsPage }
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
