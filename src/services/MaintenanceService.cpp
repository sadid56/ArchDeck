#include "MaintenanceService.h"
#include <QDirIterator>
#include <QFile>
#include <QRegularExpression>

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

    QString journalSize = QStringLiteral("Unknown");
    const auto journalRes = ShellRunner::runSync(QStringLiteral("journalctl"), {QStringLiteral("--disk-usage")});
    if (journalRes.success()) {
        static const QRegularExpression sizeRe(QStringLiteral("([0-9]+(?:\\.[0-9]+)?\\s*[BKMGT]i?)"));
        const auto match = sizeRe.match(journalRes.stdOut);
        if (match.hasMatch()) {
            journalSize = match.captured(1).simplified();
        }
    }
    if (journalSize == QStringLiteral("Unknown")) {
        const auto jDu = ShellRunner::runSync(QStringLiteral("du"), {QStringLiteral("-sh"), QStringLiteral("/var/log/journal")});
        const QString duOut = jDu.stdOut.section(QLatin1Char('\t'), 0, 0).trimmed();
        if (!duOut.isEmpty()) journalSize = duOut;
    }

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
        {QStringLiteral("journalSize"), journalSize},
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
    if (taskId == QStringLiteral("clear_cache")) {
        m_runner->runInteractive(QStringLiteral("Clean Package Cache"), QStringLiteral("/usr/bin/sudo"),
            {QStringLiteral("/bin/sh"), QStringLiteral("-c"), QStringLiteral("/usr/bin/paccache -rk1 && /usr/bin/paccache -ruk0")}, done);
        return;
    }
    if (taskId == QStringLiteral("clean_journal")) {
        m_runner->runInteractive(QStringLiteral("Clean System Logs"), QStringLiteral("/usr/bin/sudo"),
            {QStringLiteral("/usr/bin/journalctl"), QStringLiteral("--vacuum-time=2weeks")}, done);
        return;
    }
    if (taskId == QStringLiteral("refresh_keys")) {
        m_runner->runInteractive(QStringLiteral("Refresh Pacman Keyring"), QStringLiteral("/usr/bin/sudo"),
            {QStringLiteral("/usr/bin/pacman-key"), QStringLiteral("--refresh-keys")}, done);
        return;
    }
    if (taskId == QStringLiteral("rank_mirrors")) {
        m_runner->runInteractive(QStringLiteral("Optimize Download Mirrors"), QStringLiteral("/usr/bin/sudo"),
            {QStringLiteral("/usr/bin/reflector"), QStringLiteral("--latest"), QStringLiteral("10"),
             QStringLiteral("--protocol"), QStringLiteral("https"), QStringLiteral("--sort"),
             QStringLiteral("rate"), QStringLiteral("--save"), QStringLiteral("/etc/pacman.d/mirrorlist")}, done);
        return;
    }

    emit m_runner->taskFinished(QStringLiteral("Maintenance"), false, QStringLiteral("Unknown maintenance task: ") + taskId);
    if (done) done(false);
}

} // namespace ArchDeck
