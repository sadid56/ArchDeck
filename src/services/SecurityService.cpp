#include "SecurityService.h"

namespace ArchDeck {

SecurityService::SecurityService(QObject *parent)
    : QObject(parent) {}

QVariantMap SecurityService::runSecurityAudit() const {
    const bool hasUfw = ShellRunner::commandExists(QStringLiteral("ufw"));
    const bool hasFirewalld = ShellRunner::commandExists(QStringLiteral("firewall-cmd"));
    QString firewallStatus = QStringLiteral("Not installed");

    if (hasFirewalld) {
        const auto res = ShellRunner::runSync(QStringLiteral("firewall-cmd"), {QStringLiteral("--state")});
        firewallStatus = res.success() ? QStringLiteral("firewalld: ") + res.stdOut.trimmed()
                                       : QStringLiteral("firewalld: %1").arg(res.stdErr.trimmed().isEmpty() ? QStringLiteral("status unavailable") : res.stdErr.trimmed());
    } else if (hasUfw) {
        const auto res = ShellRunner::runSync(QStringLiteral("systemctl"), {QStringLiteral("is-active"), QStringLiteral("ufw")});
        firewallStatus = QStringLiteral("ufw service: ") + (res.stdOut.trimmed().isEmpty() ? QStringLiteral("status unavailable") : res.stdOut.trimmed());
    }

    const auto auditRes = ShellRunner::runSync(QStringLiteral("arch-audit"), {QStringLiteral("-q")});
    const QStringList vulnerablePkgs = auditRes.success()
        ? auditRes.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts)
        : QStringList{};

    return {
        {QStringLiteral("firewallStatus"), firewallStatus},
        {QStringLiteral("archAuditAvailable"), ShellRunner::commandExists(QStringLiteral("arch-audit"))},
        {QStringLiteral("vulnerablePackages"), vulnerablePkgs},
        {QStringLiteral("auditOk"), auditRes.success()},
        {QStringLiteral("auditError"), auditRes.stdErr.trimmed()},
        {QStringLiteral("vulnerableCount"), vulnerablePkgs.size()}
    };
}

} // namespace ArchDeck
