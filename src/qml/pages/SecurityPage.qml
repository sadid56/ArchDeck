import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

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

    Kirigami.FormLayout {
        width: page.width - Kirigami.Units.largeSpacing * 2

        Controls.Label {
            Kirigami.FormData.label: i18n("Firewall Status:")
            text: appController.securityAudit.firewallStatus ?? i18n("Checking...")
        }
        Controls.Label {
            Kirigami.FormData.label: i18n("arch-audit:")
            text: appController.securityAudit.archAuditAvailable ? i18n("Installed") : i18n("Not installed (install arch-audit for CVE scanning)")
        }
        Controls.Label {
            Kirigami.FormData.label: i18n("Vulnerable Packages:")
            text: appController.securityAudit.auditOk
                  ? (appController.securityAudit.vulnerablePackages.join(", ") || i18n("None found"))
                  : (appController.securityAudit.auditError || i18n("Scan unavailable"))
            wrapMode: Text.WordWrap
        }
    }
}
