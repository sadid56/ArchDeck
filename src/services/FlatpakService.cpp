#include "FlatpakService.h"

namespace ArchDeck {
namespace {
QString scopeFlag(const QString &scope) {
    if (scope == QStringLiteral("user")) return QStringLiteral("--user");
    if (scope == QStringLiteral("system")) return QStringLiteral("--system");
    return QStringLiteral("--installation=") + scope;
}
}
FlatpakService::FlatpakService(ShellRunner *runner, QObject *parent) : QObject(parent), m_runner(runner) {}

bool FlatpakService::isAvailable() const { return ShellRunner::commandExists(QStringLiteral("flatpak")); }

QVector<PackageItem> FlatpakService::listInstalled() const {
    QVector<PackageItem> items;
    if (!isAvailable()) return items;
    const auto result = ShellRunner::runSync(QStringLiteral("flatpak"), {QStringLiteral("list"), QStringLiteral("--app"),
        QStringLiteral("--columns=ref,name,version,origin,installation,description")});
    if (!result.success()) return items;
    for (const auto &line : result.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
        const auto cols = line.split(QLatin1Char('\t'));
        if (cols.size() < 5) continue;
        PackageItem item;
        item.id = cols[0].trimmed();
        item.name = cols[1].trimmed();
        item.version = cols[2].trimmed();
        item.repository = cols[3].trimmed();
        item.installation = cols[4].trimmed();
        item.description = cols.value(5).trimmed();
        item.source = QStringLiteral("flatpak");
        item.installed = true;
        items.append(item);
    }
    return items;
}

QVector<PackageItem> FlatpakService::search(const QString &query) const {
    QVector<PackageItem> items;
    if (!isAvailable() || query.trimmed().isEmpty()) return items;
    for (const QString &scope : {QStringLiteral("user"), QStringLiteral("system")}) {
        const auto result = ShellRunner::runSync(QStringLiteral("flatpak"), {QStringLiteral("search"), scopeFlag(scope),
            QStringLiteral("--columns=application,name,version,branch,remotes,description"), QStringLiteral("--"), query});
        if (!result.success()) continue;
        for (const auto &line : result.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
            const auto cols = line.split(QLatin1Char('\t'));
            if (cols.size() < 5) continue;
            for (const auto &remote : cols[4].split(QLatin1Char(','), Qt::SkipEmptyParts)) {
                PackageItem item;
                item.id = cols[0].trimmed() + QStringLiteral("//") + cols[3].trimmed();
                item.name = cols[1].trimmed();
                item.version = cols[2].trimmed();
                item.repository = remote.trimmed();
                item.installation = scope;
                item.description = cols.value(5).trimmed();
                item.source = QStringLiteral("flatpak");
                items.append(item);
            }
        }
    }
    return items;
}

QVector<PackageItem> FlatpakService::checkUpdates(QString &status) const {
    QVector<PackageItem> updates;
    if (!isAvailable()) { status = QStringLiteral("Unavailable"); return updates; }
    QStringList errors;
    for (const QString &scope : {QStringLiteral("user"), QStringLiteral("system")}) {
        const auto result = ShellRunner::runSync(QStringLiteral("flatpak"), {QStringLiteral("remote-ls"), scopeFlag(scope),
            QStringLiteral("--updates"), QStringLiteral("--columns=ref,name,version,origin")});
        if (!result.success()) {
            errors.append(scope + QStringLiteral(": ") + result.stdErr.trimmed());
            continue;
        }
        for (const auto &line : result.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
            const auto cols = line.split(QLatin1Char('\t'));
            if (cols.size() < 2) { errors.append(QStringLiteral("Unexpected Flatpak output")); continue; }
            PackageItem item;
            item.id = cols[0].trimmed();
            item.name = cols[1].trimmed();
            item.newVersion = cols.value(2).trimmed();
            item.repository = cols.value(3).trimmed();
            item.installation = scope;
            item.source = QStringLiteral("flatpak");
            item.hasUpdate = item.installed = true;
            updates.append(item);
        }
    }
    status = errors.isEmpty() ? QStringLiteral("Checked (user and system)") : errors.join(QStringLiteral("; "));
    return updates;
}

void FlatpakService::transaction(const QString &verb, const QString &ref, const QString &scope,
                                 const QString &origin, std::function<void(bool)> done) {
    QStringList args{verb, scopeFlag(scope), QStringLiteral("--")};
    if (verb == QStringLiteral("install")) args.append(origin);
    args.append(ref);
    m_runner->runInteractive(QStringLiteral("Flatpak %1 %2 (%3)").arg(verb, ref, scope), QStringLiteral("flatpak"), args, done);
}

void FlatpakService::uninstallUnused(std::function<void(bool)> done) {
    if (!isAvailable()) {
        if (done) done(false);
        return;
    }
    m_runner->runStreaming(
        QStringLiteral("Clean Unused Flatpak Runtimes"),
        QStringLiteral("flatpak"),
        {QStringLiteral("uninstall"), QStringLiteral("--unused"), QStringLiteral("-y")},
        [done](bool ok, int) { if (done) done(ok); });
}
}
