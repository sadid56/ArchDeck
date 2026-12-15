import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: i18n("Settings")

    Kirigami.FormLayout {
        width: page.width - Kirigami.Units.largeSpacing * 2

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
            Kirigami.FormData.label: i18n("Package Sources:")
            text: i18n("Enable Flatpak integration")
            checked: appController.settings.enableFlatpak
            onToggled: appController.settings.enableFlatpak = checked
        }

        Controls.CheckBox {
            text: i18n("Enable Snap integration")
            checked: appController.settings.enableSnap
            onToggled: appController.settings.enableSnap = checked
        }

        Controls.CheckBox {
            Kirigami.FormData.label: i18n("Updates:")
            text: i18n("Automatically check for updates on launch")
            checked: appController.settings.autoCheckUpdates
            onToggled: appController.settings.autoCheckUpdates = checked
        }
    }
}
