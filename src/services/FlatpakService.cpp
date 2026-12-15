#include "FlatpakService.h"

namespace ArchDeck {

FlatpakService::FlatpakService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

bool FlatpakService::isAvailable() const {
    return ShellRunner::commandExists(QStringLiteral("flatpak"));
}

QVector<PackageItem> FlatpakService::listInstalled() const {
    QVector<PackageItem> items;
    if (!isAvailable()) return items;

    const auto res = ShellRunner::runSync(
        QStringLiteral("flatpak"),
        {QStringLiteral("list"), QStringLiteral("--app"), QStringLiteral("--columns=application,name,version,origin,description")});
    if (!res.success()) return items;

    const auto lines = res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto &line : lines) {
        const auto cols = line.split(QLatin1Char('\t'));
        if (cols.size() >= 2) {
            PackageItem item;
            item.id = cols[0].trimmed();
            item.name = cols[1].trimmed();
            item.version = cols.size() > 2 ? cols[2].trimmed() : QString();
            item.repository = cols.size() > 3 ? cols[3].trimmed() : QStringLiteral("flathub");
            item.description = cols.size() > 4 ? cols[4].trimmed() : QString();
            item.source = QStringLiteral("flatpak");
            item.iconName = item.id;
            item.installed = true;
            items.append(std::move(item));
        }
    }
    return items;
}

QVector<PackageItem> FlatpakService::search(const QString &query) const {
    QVector<PackageItem> items;
    if (!isAvailable() || query.trimmed().isEmpty()) return items;

    const auto res = ShellRunner::runSync(
        QStringLiteral("flatpak"),
        {QStringLiteral("search"), QStringLiteral("--columns=application,name,version,remotes,description"), query});
    if (!res.success()) return items;

    const auto lines = res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto &line : lines) {
        const auto cols = line.split(QLatin1Char('\t'));
        if (cols.size() >= 2) {
            PackageItem item;
            item.id = cols[0].trimmed();
            item.name = cols[1].trimmed();
            item.version = cols.size() > 2 ? cols[2].trimmed() : QString();
            item.repository = cols.size() > 3 ? cols[3].trimmed() : QStringLiteral("flathub");
            item.description = cols.size() > 4 ? cols[4].trimmed() : QString();
            item.source = QStringLiteral("flatpak");
            item.iconName = item.id;
            items.append(std::move(item));
        }
    }
    return items;
}

QVector<PackageItem> FlatpakService::checkUpdates(QString &status) const {
    status = QStringLiteral("Checked");
    QVector<PackageItem> updates;
    if (!isAvailable()) { status = QStringLiteral("Unavailable"); return updates; }

    const auto res = ShellRunner::runSync(
        QStringLiteral("flatpak"),
        {QStringLiteral("remote-ls"), QStringLiteral("--updates"), QStringLiteral("--app"), QStringLiteral("--columns=application,name,version")});
    if (!res.success()) { status = QStringLiteral("Check failed: %1").arg(res.stdErr.trimmed()); return updates; }

    const auto lines = res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto &line : lines) {
        const auto cols = line.split(QLatin1Char('\t'));
        if (cols.size() >= 2) {
            PackageItem item;
            item.id = cols[0].trimmed();
            item.name = cols[1].trimmed();
            item.newVersion = cols.size() > 2 ? cols[2].trimmed() : QString();
            item.source = QStringLiteral("flatpak");
            item.repository = QStringLiteral("flathub");
            item.installed = true;
            item.hasUpdate = true;
            updates.append(std::move(item));
        }
    }
    return updates;
}

void FlatpakService::install(const QString &appId, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Flatpak Install: %1").arg(appId),
        QStringLiteral("flatpak"),
        {QStringLiteral("install"), QStringLiteral("-y"), appId},
        [done](bool ok, int) { if (done) done(ok); });
}

void FlatpakService::remove(const QString &appId, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Flatpak Remove: %1").arg(appId),
        QStringLiteral("flatpak"),
        {QStringLiteral("uninstall"), QStringLiteral("-y"), appId},
        [done](bool ok, int) { if (done) done(ok); });
}

void FlatpakService::updateAll(std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Flatpak Update All"),
        QStringLiteral("flatpak"),
        {QStringLiteral("update"), QStringLiteral("-y")},
        [done](bool ok, int) { if (done) done(ok); });
}

} // namespace ArchDeck
