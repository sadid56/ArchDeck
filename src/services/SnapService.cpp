#include "SnapService.h"

namespace ArchDeck {

SnapService::SnapService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

bool SnapService::isAvailable() const {
    return ShellRunner::commandExists(QStringLiteral("snap"));
}

QVector<PackageItem> SnapService::listInstalled() const {
    QVector<PackageItem> items;
    if (!isAvailable()) return items;

    const auto res = ShellRunner::runSync(QStringLiteral("snap"), {QStringLiteral("list")});
    if (!res.success()) return items;

    const auto lines = res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (int i = 1; i < lines.size(); ++i) {
        const auto cols = lines[i].split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (cols.size() >= 2) {
            PackageItem item;
            item.id = cols[0];
            item.name = cols[0];
            item.version = cols[1];
            item.source = QStringLiteral("snap");
            item.repository = QStringLiteral("snapcraft");
            item.installed = true;
            items.append(std::move(item));
        }
    }
    return items;
}

QVector<PackageItem> SnapService::search(const QString &query) const {
    QVector<PackageItem> items;
    if (!isAvailable() || query.trimmed().isEmpty()) return items;

    const auto res = ShellRunner::runSync(QStringLiteral("snap"), {QStringLiteral("find"), query});
    if (!res.success()) return items;

    const auto lines = res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (int i = 1; i < lines.size(); ++i) {
        const auto cols = lines[i].split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (cols.size() >= 5) {
            PackageItem item;
            item.id = cols[0];
            item.name = cols[0];
            item.version = cols[1];
            item.description = cols.mid(4).join(QLatin1Char(' '));
            item.source = QStringLiteral("snap");
            item.repository = QStringLiteral("snapcraft");
            items.append(std::move(item));
        }
    }
    return items;
}

void SnapService::install(const QString &snapName, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Snap Install: %1").arg(snapName),
        QStringLiteral("pkexec"),
        {QStringLiteral("snap"), QStringLiteral("install"), snapName},
        [done](bool ok, int) { if (done) done(ok); });
}

void SnapService::remove(const QString &snapName, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Snap Remove: %1").arg(snapName),
        QStringLiteral("pkexec"),
        {QStringLiteral("snap"), QStringLiteral("remove"), snapName},
        [done](bool ok, int) { if (done) done(ok); });
}

void SnapService::refreshAll(std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Snap Refresh"),
        QStringLiteral("pkexec"),
        {QStringLiteral("snap"), QStringLiteral("refresh")},
        [done](bool ok, int) { if (done) done(ok); });
}

} // namespace ArchDeck
