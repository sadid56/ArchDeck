import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    title: i18n("Settings")

    FileDialog {
        id: trayIconDialog
        title: i18n("Select Custom Tray Icon")
        nameFilters: [i18n("Icons (*.svg *.png *.ico)"), i18n("All Files (*)")]
        onAccepted: appController.settings.customTrayIconPath = selectedFile
    }

    ColumnLayout {
        x: Kirigami.Units.largeSpacing
        width: page.width - Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.largeSpacing

        SettingsSection {
            title: i18n("Package Sources & AUR")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "system-search"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Identify AUR Packages"); font.bold: true }
                    Controls.Label {
                        text: i18n("Look up installed foreign package names in the AUR.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Switch {
                    checked: appController.settings.identifyAur
                    onToggled: appController.settings.identifyAur = checked
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "utilities-terminal"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Preferred AUR Helper"); font.bold: true }
                    Controls.Label {
                        text: i18n("Choose which AUR helper ArchDeck uses for searching and installing AUR packages.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.ComboBox {
                    model: ["yay", "paru"]
                    currentIndex: appController.settings.aurHelper === "paru" ? 1 : 0
                    onActivated: appController.settings.aurHelper = currentText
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
                    Controls.Label { text: i18n("Flatpak Integration"); font.bold: true }
                    Controls.Label {
                        text: i18n("Include Flatpak applications in Explore, Installed, and Updates.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Switch {
                    checked: appController.settings.enableFlatpak
                    onToggled: appController.settings.enableFlatpak = checked
                }
            }
        }

        SettingsSection {
            title: i18n("System Tray & Updates")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "window-restore"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Minimize to System Tray"); font.bold: true }
                    Controls.Label {
                        text: i18n("Keep ArchDeck running in the KDE system tray when closing the window.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Switch {
                    checked: appController.settings.minimizeToTray
                    onToggled: appController.settings.minimizeToTray = checked
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "system-run"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Start Silently in Tray"); font.bold: true }
                    Controls.Label {
                        text: i18n("Launch ArchDeck in the system tray automatically when you log in.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Switch {
                    checked: appController.settings.autoStartInTray
                    onToggled: appController.settings.autoStartInTray = checked
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "preferences-desktop-icons"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Tray Icon Style"); font.bold: true }
                    Controls.Label {
                        text: appController.settings.trayIconStyle === "custom"
                              ? (appController.settings.customTrayIconPath || i18n("Select a custom SVG or PNG icon file."))
                              : i18n("Customize the appearance of the ArchDeck system tray icon.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; elide: Text.ElideMiddle; Layout.fillWidth: true
                    }
                }
                Controls.Button {
                    visible: appController.settings.trayIconStyle === "custom"
                    text: i18n("Browse…")
                    icon.name: "document-open"
                    onClicked: trayIconDialog.open()
                }
                Controls.ComboBox {
                    property var styleValues: ["white", "colorful", "system", "custom"]
                    model: [
                        i18n("Monochrome White"),
                        i18n("Colorful ArchDeck"),
                        i18n("System Theme"),
                        i18n("Custom SVG / Image")
                    ]
                    currentIndex: Math.max(0, styleValues.indexOf(appController.settings.trayIconStyle))
                    onActivated: appController.settings.trayIconStyle = styleValues[currentIndex]
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "system-software-update"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Check Updates on Launch"); font.bold: true }
                    Controls.Label {
                        text: i18n("Automatically check for system and application updates when ArchDeck starts.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Switch {
                    checked: appController.settings.autoCheckUpdates
                    onToggled: appController.settings.autoCheckUpdates = checked
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "view-history"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Background Check Interval"); font.bold: true }
                    Controls.Label {
                        text: i18n("How often ArchDeck checks for updates in the background.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.ComboBox {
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
            }
        }

        SettingsSection {
            title: i18n("ArchDeck App Updates")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "archdeck"; fallback: "qrc:/icons/archdeck_icon.svg"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("ArchDeck v%1", Qt.application.version); font.bold: true }
                    Controls.Label {
                        text: Boolean(appController.selfUpdateInfo.checked)
                              ? (Boolean(appController.selfUpdateInfo.available)
                                 ? i18n("Update available: v%1", appController.selfUpdateInfo.latestVersion || "")
                                 : i18n("ArchDeck is up to date."))
                              : i18n("Check GitHub Releases for newer versions of ArchDeck.")
                        color: Boolean(appController.selfUpdateInfo.checked) && Boolean(appController.selfUpdateInfo.available)
                               ? Kirigami.Theme.positiveTextColor
                               : Kirigami.Theme.textColor
                        opacity: Boolean(appController.selfUpdateInfo.checked) && Boolean(appController.selfUpdateInfo.available) ? 1.0 : 0.7
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                Controls.Button {
                    visible: Boolean(appController.selfUpdateInfo.available)
                    text: i18n("Update via AUR")
                    icon.name: "system-software-update"
                    enabled: Boolean(appController.selfUpdateInfo.aurHelperAvailable) && !appController.shellRunner.running
                    onClicked: appController.updateArchDeckViaAur()
                }
                Controls.Button {
                    visible: Boolean(appController.selfUpdateInfo.available)
                    text: i18n("Release Page")
                    icon.name: "internet-web-browser"
                    onClicked: Qt.openUrlExternally(appController.selfUpdateInfo.releaseUrl || "")
                }
                Controls.Button {
                    text: i18n("Check for Updates")
                    icon.name: "view-refresh"
                    onClicked: appController.checkSelfUpdate()
                }
            }
        }

        Item { implicitHeight: Kirigami.Units.largeSpacing }
    }
}
