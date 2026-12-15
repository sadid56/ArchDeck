import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    title: i18n("Security Audit")

    Component.onCompleted: appController.refreshSecurity()

    actions: [
        Kirigami.Action {
            text: i18n("Re-run Audit")
            icon.name: "security-high"
            onTriggered: appController.refreshSecurity()
        }
    ]

    ColumnLayout {
        x: Kirigami.Units.largeSpacing
        width: page.width - Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.largeSpacing

        SettingsSection {
            title: i18n("Security Overview")

            GridLayout {
                Layout.fillWidth: true
                columns: page.width >= 720 ? 3 : 1
                columnSpacing: Kirigami.Units.largeSpacing * 2
                rowSpacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.mediumSpacing
                    Kirigami.Icon { source: "security-high"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                    ColumnLayout {
                        spacing: 1
                        Controls.Label { text: i18n("Firewall"); opacity: 0.65; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                        Controls.Label {
                            readonly property string fw: appController.securityAudit.firewallStatus ?? i18n("Checking…")
                            readonly property bool fwActive: fw.indexOf("running") !== -1 || fw.indexOf("active") !== -1
                            text: fw
                            font.bold: true
                            color: fwActive ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.neutralTextColor
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.mediumSpacing
                    Kirigami.Icon { source: "package-x-generic"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                    ColumnLayout {
                        spacing: 1
                        Controls.Label { text: i18n("CVE Scanner"); opacity: 0.65; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                        Controls.Label {
                            text: appController.securityAudit.archAuditAvailable ? i18n("arch-audit ready") : i18n("Not installed")
                            font.bold: true
                            color: appController.securityAudit.archAuditAvailable ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.neutralTextColor
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.mediumSpacing
                    Kirigami.Icon {
                        source: Number(appController.securityAudit.vulnerableCount ?? 0) > 0 ? "dialog-warning" : "checkmark"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    ColumnLayout {
                        spacing: 1
                        Controls.Label { text: i18n("Vulnerable Packages"); opacity: 0.65; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                        Controls.Label {
                            readonly property int vulnCount: Number(appController.securityAudit.vulnerableCount ?? 0)
                            text: appController.securityAudit.archAuditAvailable
                                  ? (vulnCount > 0 ? i18n("%1 found", vulnCount) : i18n("0 found"))
                                  : i18n("Unavailable")
                            font.bold: true
                            color: !appController.securityAudit.archAuditAvailable
                                   ? Kirigami.Theme.disabledTextColor
                                   : (vulnCount > 0 ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.positiveTextColor)
                        }
                    }
                }
            }
        }

        SettingsSection {
            title: i18n("Protection & Vulnerability Scanning")

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "security-high"; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Kirigami.Units.iconSizes.medium }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Controls.Label { text: i18n("Firewall Protection"); font.bold: true }
                    Controls.Label {
                        text: i18n("Checks active firewall daemon (firewalld or ufw) protecting incoming network connections.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Label {
                    text: appController.securityAudit.firewallStatus ?? i18n("Checking…")
                    font.bold: true
                }
                Controls.Button {
                    visible: (appController.securityAudit.firewallStatus ?? "") === "Not installed"
                    text: i18n("Install ufw")
                    icon.name: "download"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.installPackage("ufw", "pacman", "extra", "")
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
                    Controls.Label { text: i18n("CVE Vulnerability Scanner (arch-audit)"); font.bold: true }
                    Controls.Label {
                        text: appController.securityAudit.archAuditAvailable
                              ? i18n("Scans installed packages against Arch Security Advisories for known CVEs.")
                              : i18n("Install 'arch-audit' to scan installed packages for known security vulnerabilities.")
                        opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                Controls.Button {
                    visible: !(appController.securityAudit.archAuditAvailable ?? false)
                    text: i18n("Install arch-audit")
                    icon.name: "download"
                    enabled: !appController.shellRunner.running
                    onClicked: appController.installPackage("arch-audit", "pacman", "extra", "")
                }
                Controls.Button {
                    visible: Boolean(appController.securityAudit.archAuditAvailable)
                    text: i18n("Scan Now")
                    icon.name: "view-refresh"
                    enabled: !appController.busy
                    onClicked: appController.refreshSecurity()
                }
            }
        }

        SettingsSection {
            title: i18n("Vulnerable Packages (%1)", appController.securityAudit.vulnerableCount ?? 0)
            visible: Boolean(appController.securityAudit.archAuditAvailable) && Number(appController.securityAudit.vulnerableCount ?? 0) > 0

            Repeater {
                model: appController.securityAudit.vulnerablePackages ?? []
                delegate: RowLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.mediumSpacing
                    Kirigami.Icon { source: "dialog-warning"; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium }
                    Controls.Label {
                        text: modelData
                        font.family: "monospace"
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    Controls.Button {
                        text: i18n("Review Upgrade")
                        icon.name: "system-software-update"
                        enabled: !appController.shellRunner.running
                        onClicked: appController.updateSource("pacman", "", "")
                    }
                }
            }
        }

        Item { implicitHeight: Kirigami.Units.largeSpacing }
    }
}
