#include "AurService.h"
#include <QRegularExpression>
#include <QSet>

namespace ArchDeck {

AurService::AurService(ShellRunner *runner, SettingsManager *settings, QObject *parent)
    : QObject(parent)
    , m_runner(runner)
    , m_settings(settings) {}

QString AurService::activeHelper() const {
    const QString preferred = m_settings->aurHelper();
    if ((preferred == QStringLiteral("yay") || preferred == QStringLiteral("paru")) && ShellRunner::commandExists(preferred)) {
        return preferred;
    }
    if (ShellRunner::commandExists(QStringLiteral("yay"))) return QStringLiteral("yay");
    if (ShellRunner::commandExists(QStringLiteral("paru"))) return QStringLiteral("paru");
    return {};
}

QString AurService::fetchPkgbuild(const QString &pkgName) const {
    const QString helper = activeHelper();
    if (helper.isEmpty()) return {};
    const auto res = ShellRunner::runSync(helper, {QStringLiteral("-Gp"), QStringLiteral("--"), pkgName}, 15000);
    return res.success() ? res.stdOut : QString();
}

void AurService::identifyForeignPackages(QVector<PackageItem> &packages) const {
    const QString helper = activeHelper();
    if (helper.isEmpty()) return;
    QStringList names;
    for (const auto &pkg : packages)
        if (pkg.source == QStringLiteral("foreign")) names.append(pkg.id);
    QSet<QString> found;
    for (qsizetype start = 0; start < names.size(); start += 100) {
        QStringList args{QStringLiteral("-Si"), QStringLiteral("--aur"), QStringLiteral("--")};
        args.append(names.mid(start, 100));
        const auto result = ShellRunner::runSync(helper, args);
        for (const auto &line : result.stdOut.split(QLatin1Char('\n'))) {
            if (line.section(QLatin1Char(':'), 0, 0).trimmed() == QStringLiteral("Name"))
                found.insert(line.section(QLatin1Char(':'), 1).trimmed());
        }
    }
    for (auto &pkg : packages) {
        if (pkg.source == QStringLiteral("foreign") && found.contains(pkg.id)) {
            pkg.source = QStringLiteral("aur");
            pkg.repository = QStringLiteral("AUR");
        }
    }
}

QVector<PackageItem> AurService::searchAur(const QString &query) const {
    QVector<PackageItem> items;
    const QString helper = activeHelper();
    if (helper.isEmpty() || query.trimmed().isEmpty()) return items;

    const auto res = ShellRunner::runSync(helper, {QStringLiteral("-Ssa"), QStringLiteral("--color=never"), QStringLiteral("--"), query});
    if (!res.success()) return items;

    static const QRegularExpression ansiRe(QStringLiteral("\x1b\\[[0-9;]*m"));
    const auto lines = res.stdOut.split(QLatin1Char('\n'));
    for (int i = 0; i + 1 < lines.size(); ++i) {
        const QString header = QString(lines[i]).remove(ansiRe).trimmed();
        if (!header.startsWith(QStringLiteral("aur/"))) continue;
        const auto parts = header.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (parts.size() >= 2) {
            PackageItem item;
            item.id = parts[0].mid(4);
            item.name = item.id;
            item.iconName = item.id;
            item.version = parts[1];
            item.description = QString(lines[i + 1]).remove(ansiRe).trimmed();
            item.source = QStringLiteral("aur");
            item.repository = QStringLiteral("AUR");
            item.installed = header.contains(QStringLiteral("[installed]"));
            items.append(std::move(item));
            ++i;
        }
        if (items.size() >= 100) break;
    }
    return items;
}

QVector<PackageItem> AurService::checkUpdates(QString &status) const {
    status = QStringLiteral("Checked");
    QVector<PackageItem> updates;
    const QString helper = activeHelper();
    if (helper.isEmpty()) { status = QStringLiteral("No AUR helper"); return updates; }

    const auto res = ShellRunner::runSync(helper, {QStringLiteral("-Qua")});
    if (!res.success()) {
        if (res.exitCode == 1 && res.stdErr.trimmed().isEmpty()) {
            return updates;
        }
        status = QStringLiteral("Check failed: %1").arg(res.stdErr.trimmed());
        return updates;
    }

    const auto lines = res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto &line : lines) {
        const auto parts = line.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (parts.size() >= 4 && parts[2] == QStringLiteral("->")) {
            PackageItem item;
            item.id = parts[0];
            item.name = parts[0];
            item.version = parts[1];
            item.newVersion = parts[3];
            item.source = QStringLiteral("aur");
            item.repository = QStringLiteral("AUR");
            item.installed = true;
            item.hasUpdate = true;
            updates.append(std::move(item));
        }
    }
    return updates;
}

void AurService::installPackage(const QString &pkgName, std::function<void(bool)> done) {
    const QString helper = activeHelper();
    if (helper.isEmpty()) {
        if (done) done(false);
        return;
    }
    m_runner->runInteractive(
        QStringLiteral("AUR Install: %1").arg(pkgName),
        helper,
        {QStringLiteral("-S"), QStringLiteral("--aur"), QStringLiteral("--"), pkgName},
        done);
}

void AurService::removePackage(const QString &pkgName, std::function<void(bool)> done) {
    const QString helper = activeHelper();
    if (helper.isEmpty()) {
        if (done) done(false);
        return;
    }
    m_runner->runInteractive(
        QStringLiteral("AUR Remove: %1").arg(pkgName),
        helper,
        {QStringLiteral("-Rs"), QStringLiteral("--"), pkgName},
        done);
}

void AurService::upgradeAll(std::function<void(bool)> done) {
    const QString helper = activeHelper();
    if (helper.isEmpty()) {
        if (done) done(false);
        return;
    }
    m_runner->runInteractive(
        QStringLiteral("AUR Upgrade (%1 -Sua)").arg(helper),
        helper,
        {QStringLiteral("-Sua")},
        done);
}

} // namespace ArchDeck
