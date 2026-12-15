#include "MaintenanceService.h"
#include <QDirIterator>
#include <QFile>

namespace ArchDeck {

MaintenanceService::MaintenanceService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

QVariantMap MaintenanceService::fetchSystemHealth() const {
    const auto orphansRes = ShellRunner::runSync(QStringLiteral("pacman"), {QStringLiteral("-Qtdq")});
    const QStringList orphans = orphansRes.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);

    const auto failedUnitsRes = ShellRunner::runSync(QStringLiteral("systemctl"), {QStringLiteral("--failed"), QStringLiteral("--no-legend"), QStringLiteral("--plain")});
    const QStringList failedUnits = failedUnitsRes.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);

    const auto db = ShellRunner::runSync(QStringLiteral("pacman-conf"), {QStringLiteral("DBPath")});
    const QString lock = QDir(db.stdOut.trimmed()).filePath(QStringLiteral("db.lck"));
    QString lockStatus = QStringLiteral("Unknown");
    if (db.success() && !db.stdOut.trimmed().isEmpty()) {
        lockStatus = QFile::exists(lock) ? QStringLiteral("Lock present at %1. Check the active package manager.").arg(lock)
                                         : QStringLiteral("Unlocked");
    }
    const auto cacheSizeRes = ShellRunner::runSync(QStringLiteral("du"), {QStringLiteral("-sh"), QStringLiteral("/var/cache/pacman/pkg")});
    const QString cacheSize = cacheSizeRes.stdOut.section(QLatin1Char('\t'), 0, 0).trimmed();

    QStringList pacnewFiles;
    QDirIterator it(QStringLiteral("/etc"),
                    {QStringLiteral("*.pacnew"), QStringLiteral("*.pacsave")},
                    QDir::Files,
                    QDirIterator::Subdirectories);
    while (it.hasNext()) {
        pacnewFiles.append(it.next());
    }

    return {
        {QStringLiteral("orphanCount"), orphansRes.success() || (orphansRes.exitCode == 1 && orphansRes.stdErr.trimmed().isEmpty()) ? QString::number(orphans.size()) : QStringLiteral("Unknown")},
        {QStringLiteral("orphans"), orphans},
        {QStringLiteral("failedUnitCount"), failedUnitsRes.success() ? QString::number(failedUnits.size()) : QStringLiteral("Unknown")},
        {QStringLiteral("failedUnits"), failedUnits},
        {QStringLiteral("pacmanCacheSize"), cacheSize.isEmpty() ? QStringLiteral("Unknown") : cacheSize},
        {QStringLiteral("dbLockStatus"), lockStatus},
        {QStringLiteral("pacnewCount"), pacnewFiles.size()},
        {QStringLiteral("pacnewFiles"), pacnewFiles},
        {QStringLiteral("reflectorAvailable"), ShellRunner::commandExists(QStringLiteral("reflector"))}
    };
}

void MaintenanceService::runTask(const QString &taskId, std::function<void(bool)> done) {
    if (taskId == QStringLiteral("remove_orphans")) {
        const auto query = ShellRunner::runSync(QStringLiteral("pacman"), {QStringLiteral("-Qtdq")});
        const auto names = query.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        if (!query.success() || names.isEmpty()) {
            emit m_runner->taskFinished(QStringLiteral("Orphan removal"), false, QStringLiteral("No verified orphan list available."));
            if (done) done(false);
            return;
        }
        QStringList args{QStringLiteral("/usr/bin/pacman"), QStringLiteral("-Rs"), QStringLiteral("--")};
        args.append(names);
        m_runner->runInteractive(QStringLiteral("Review orphan removal"), QStringLiteral("/usr/bin/sudo"), args, done);
        return;
    }
    m_runner->runPrivilegedKAuth(
        QStringLiteral("Maintenance: %1").arg(taskId),
        QStringLiteral("org.archdeck.auth.maintenance"),
        {{QStringLiteral("task"), taskId}},
        [done](bool ok, const QString &) {
            if (done) done(ok);
        });
}

} // namespace ArchDeck
