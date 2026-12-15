import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    title: i18n("Arch Maintenance")

    Component.onCompleted: appController.refreshHealth()

    actions: [
        Kirigami.Action {
            text: i18n("Refresh Health")
            icon.name: "view-refresh"
            onTriggered: appController.refreshHealth()
        }
    ]

    ColumnLayout {
        x: Kirigami.Units.largeSpacing
        width: page.width - Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.largeSpacing

        SettingsSection {
            title: i18n("System Health")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon { source: "drive-harddisk"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                Controls.Label { text: i18n("Package Cache"); Layout.fillWidth: true }
                Controls.Label { text: appController.healthSummary.pacmanCacheSize ?? "—"; font.bold: true }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon { source: "utilities-log-viewer"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                Controls.Label { text: i18n("System Logs"); Layout.fillWidth: true }
                Controls.Label { text: appController.healthSummary.journalSize ?? "—"; font.bold: true }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon { source: "package-x-generic"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                Controls.Label { text: i18n("Unused Orphans"); Layout.fillWidth: true }
                Controls.Label {
                    text: (appController.healthSummary.orphanCount ?? "…").toString()
                    font.bold: true
                    color: Number(appController.healthSummary.orphanCount ?? 0) > 0 ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.positiveTextColor
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon { source: "object-unlocked"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                Controls.Label { text: i18n("Pacman DB Lock"); Layout.fillWidth: true }
                Controls.Label {
                    text: appController.healthSummary.dbLockStatus ?? i18n("Checking…")
                    font.bold: true
                    color: (appController.healthSummary.dbLockStatus ?? "") === "Unlocked" ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.neutralTextColor
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon { source: "system-run"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                Controls.Label { text: i18n("Failed Systemd Units"); Layout.fillWidth: true }
                Controls.Label {
                    text: (appController.healthSummary.failedUnitCount ?? "0").toString()
                    font.bold: true
                    color: Number(appController.healthSummary.failedUnitCount ?? 0) > 0 ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.positiveTextColor
                }
            }
        }

        SettingsSection {
            title: i18n("Cleanup & Optimization")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "edit-clear"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Clean Package Cache"); font.bold: true }
                    Controls.Label {
                        text: i18n("Keep only the latest version of installed packages and remove uninstalled cached tarballs.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Label {
                    text: appController.healthSummary.pacmanCacheSize ?? "—"
                    font.bold: true; opacity: 0.85
                }
                Controls.Button {
                    text: i18n("Clean Cache")
                    icon.name: "edit-clear"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.runMaintenanceTask("clear_cache")
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "edit-clear-history"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Clean System Logs"); font.bold: true }
                    Controls.Label {
                        text: i18n("Remove systemd journal logs older than 2 weeks to reclaim storage.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Label {
                    text: appController.healthSummary.journalSize ?? "—"
                    font.bold: true; opacity: 0.85
                }
                Controls.Button {
                    text: i18n("Clean Logs")
                    icon.name: "edit-clear-history"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.runMaintenanceTask("clean_journal")
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "edit-delete"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Remove Orphan Packages"); font.bold: true }
                    Controls.Label {
                        text: i18n("Uninstall dependency packages that are no longer needed by any installed app.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Label {
                    text: (appController.healthSummary.orphanCount ?? "0").toString()
                    font.bold: true; opacity: 0.85
                }
                Controls.Button {
                    text: i18n("Remove Orphans")
                    icon.name: "edit-delete"
                    enabled: !appController.shellRunner.running && Number(appController.healthSummary.orphanCount ?? 0) > 0
                    onClicked: appController.runMaintenanceTask("remove_orphans")
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "package-x-generic"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Clean Unused Flatpak Runtimes"); font.bold: true }
                    Controls.Label {
                        text: i18n("Remove orphaned Flatpak runtimes and extensions no longer needed by any app.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Button {
                    text: i18n("User")
                    icon.name: "edit-clear"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.runMaintenanceTask("clean_flatpak_user")
                }
                Controls.Button {
                    text: i18n("System")
                    icon.name: "edit-clear"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.runMaintenanceTask("clean_flatpak_system")
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "dialog-password"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Refresh Package Keyring"); font.bold: true }
                    Controls.Label {
                        text: i18n("Update PGP keys used to verify Arch Linux package signatures.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Button {
                    text: i18n("Refresh Keys")
                    icon.name: "dialog-password"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.runMaintenanceTask("refresh_keys")
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "network-server"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Optimize Download Mirrors"); font.bold: true }
                    Controls.Label {
                        text: appController.healthSummary.reflectorAvailable
                              ? i18n("Rank and switch to the 10 fastest HTTPS mirrors for faster downloads.")
                              : i18n("Install 'reflector' to enable automatic mirrorlist optimization.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Button {
                    text: i18n("Optimize")
                    icon.name: "network-server"
                    enabled: !appController.shellRunner.running && (appController.healthSummary.reflectorAvailable ?? false)
                    onClicked: appController.runMaintenanceTask("rank_mirrors")
                }
            }
        }

        SettingsSection {
            title: i18n("Pending .pacnew / .pacsave Config Files")
            visible: (appController.healthSummary.pacnewCount ?? 0) > 0

            Repeater {
                model: appController.healthSummary.pacnewFiles ?? []
                delegate: RowLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    Controls.Label {
                        text: modelData
                        font.family: "monospace"
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                    }
                    Controls.Button {
                        text: i18n("Merge / Diff")
                        icon.name: "document-edit"
                        onClicked: appController.openPacnewDiff(modelData)
                    }
                }
            }
        }

        Item { implicitHeight: Kirigami.Units.largeSpacing }
    }
}
