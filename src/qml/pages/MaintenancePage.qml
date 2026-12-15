import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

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
        width: page.width - Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            Controls.Label {
                Kirigami.FormData.label: i18n("Orphan Packages:")
                text: (appController.healthSummary.orphanCount ?? 0).toString()
            }
            Controls.Label {
                Kirigami.FormData.label: i18n("Pacman Cache Size:")
                text: appController.healthSummary.pacmanCacheSize ?? "—"
            }
            Controls.Label {
                Kirigami.FormData.label: i18n("Failed Systemd Units:")
                text: (appController.healthSummary.failedUnitCount ?? 0).toString()
            }
            Controls.Label {
                Kirigami.FormData.label: i18n("Pacman DB Lock:")
                text: appController.healthSummary.dbLocked ? i18n("Locked (/var/lib/pacman/db.lck)") : i18n("Unlocked")
            }
            Controls.Label {
                Kirigami.FormData.label: i18n(".pacnew / .pacsave:")
                text: (appController.healthSummary.pacnewCount ?? 0).toString()
            }
        }

        Kirigami.CardsLayout {
            Layout.fillWidth: true
            maximumColumns: 2

            Kirigami.Card {
                banner.title: i18n("Clean Package Cache")
                contentItem: Controls.Label {
                    text: i18n("Keep the latest 2 versions and remove old cached tarballs via paccache.")
                    wrapMode: Text.WordWrap
                }
                actions: [
                    Kirigami.Action {
                        text: i18n("Run paccache -rk2")
                        icon.name: "edit-clear"
                        enabled: !appController.shellRunner.running
                        onTriggered: appController.runMaintenanceTask("clear_cache")
                    }
                ]
            }

            Kirigami.Card {
                banner.title: i18n("Remove Orphan Packages")
                contentItem: Controls.Label {
                    text: i18n("Remove packages installed as dependencies that are no longer required.")
                    wrapMode: Text.WordWrap
                }
                actions: [
                    Kirigami.Action {
                        text: i18n("Remove Orphans")
                        icon.name: "edit-delete"
                        enabled: !appController.shellRunner.running
                        onTriggered: appController.runMaintenanceTask("remove_orphans")
                    }
                ]
            }

            Kirigami.Card {
                banner.title: i18n("Refresh Pacman Keyring")
                contentItem: Controls.Label {
                    text: i18n("Refresh PGP keys using pacman-key --refresh-keys.")
                    wrapMode: Text.WordWrap
                }
                actions: [
                    Kirigami.Action {
                        text: i18n("Refresh Keys")
                        icon.name: "dialog-password"
                        enabled: !appController.shellRunner.running
                        onTriggered: appController.runMaintenanceTask("refresh_keys")
                    }
                ]
            }

            Kirigami.Card {
                banner.title: i18n("Rank Fastest Mirrors")
                contentItem: Controls.Label {
                    text: appController.healthSummary.reflectorAvailable
                          ? i18n("Update /etc/pacman.d/mirrorlist with the 10 fastest HTTPS mirrors via reflector.")
                          : i18n("Install 'reflector' to enable automatic mirrorlist ranking.")
                    wrapMode: Text.WordWrap
                }
                actions: [
                    Kirigami.Action {
                        text: i18n("Run Reflector")
                        icon.name: "network-server"
                        enabled: !appController.shellRunner.running && (appController.healthSummary.reflectorAvailable ?? false)
                        onTriggered: appController.runMaintenanceTask("rank_mirrors")
                    }
                ]
            }
        }

        Kirigami.Heading {
            text: i18n("Pending .pacnew / .pacsave Config Files")
            level: 3
            visible: (appController.healthSummary.pacnewCount ?? 0) > 0
        }

        Repeater {
            model: appController.healthSummary.pacnewFiles ?? []
            delegate: Kirigami.AbstractCard {
                required property string modelData
                Layout.fillWidth: true
                contentItem: RowLayout {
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
    }
}
