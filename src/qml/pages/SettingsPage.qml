import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: i18n("Settings")

    Kirigami.FormLayout {
        width: page.width - Kirigami.Units.largeSpacing * 2

        Controls.CheckBox {
            text: i18n("Look up installed foreign package names in the AUR")
            checked: appController.settings.identifyAur
            onToggled: appController.settings.identifyAur = checked
        }
        Controls.ComboBox {
            Kirigami.FormData.label: i18n("Preferred AUR Helper:")
            model: ["yay", "paru"]
            currentIndex: appController.settings.aurHelper === "paru" ? 1 : 0
            onActivated: appController.settings.aurHelper = currentText
        }

        Controls.CheckBox {
            Kirigami.FormData.label: i18n("System Tray:")
            text: i18n("Minimize to KDE system tray on close")
            checked: appController.settings.minimizeToTray
            onToggled: appController.settings.minimizeToTray = checked
        }

        Controls.CheckBox {
            text: i18n("Start silently in tray on login")
            checked: appController.settings.autoStartInTray
            onToggled: appController.settings.autoStartInTray = checked
        }

        Controls.CheckBox {
            Kirigami.FormData.label: i18n("Package Sources:")
            text: i18n("Enable Flatpak integration")
            checked: appController.settings.enableFlatpak
            onToggled: appController.settings.enableFlatpak = checked
        }

        Controls.CheckBox {
            Kirigami.FormData.label: i18n("Updates:")
            text: i18n("Automatically check for updates on launch")
            checked: appController.settings.autoCheckUpdates
            onToggled: appController.settings.autoCheckUpdates = checked
        }

        Controls.ComboBox {
            Kirigami.FormData.label: i18n("Background Check Interval:")
            property var hourValues: [0, 1, 3, 6, 12, 24]
            model: [
                i18n("Off"),
                i18n("Every 1 hour"),
                i18n("Every 3 hours"),
                i18n("Every 6 hours"),
                i18n("Every 12 hours"),
                i18n("Every 24 hours")
            ]
            currentIndex: Math.max(0, hourValues.indexOf(appController.settings.updateIntervalHours))
            onActivated: appController.settings.updateIntervalHours = hourValues[currentIndex]
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("ArchDeck App Updates")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Current Version:")
            spacing: Kirigami.Units.smallSpacing
            Controls.Label {
                text: "v" + Qt.application.version
                font.bold: true
            }
            Controls.Button {
                text: i18n("Check for Updates")
                icon.name: "view-refresh"
                onClicked: appController.checkSelfUpdate()
            }
        }

        Controls.Label {
            visible: Boolean(appController.selfUpdateInfo.checked)
            text: Boolean(appController.selfUpdateInfo.available)
                  ? i18n("Update available: v%1", appController.selfUpdateInfo.latestVersion || "")
                  : i18n("ArchDeck is up to date.")
            color: Boolean(appController.selfUpdateInfo.available)
                   ? Kirigami.Theme.positiveTextColor
                   : Kirigami.Theme.textColor
        }

        RowLayout {
            visible: Boolean(appController.selfUpdateInfo.available)
            spacing: Kirigami.Units.smallSpacing
            Controls.Button {
                text: i18n("Update via AUR")
                icon.name: "system-software-update"
                enabled: Boolean(appController.selfUpdateInfo.aurHelperAvailable) && !appController.shellRunner.running
                onClicked: appController.updateArchDeckViaAur()
            }
            Controls.Button {
                text: i18n("Open Release Page")
                icon.name: "internet-web-browser"
                onClicked: Qt.openUrlExternally(appController.selfUpdateInfo.releaseUrl || "")
            }
        }
    }
}
