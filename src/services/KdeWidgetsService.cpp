#include "KdeWidgetsService.h"
#include <KPackage/PackageLoader>
#include <KPluginMetaData>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

namespace ArchDeck {

namespace {

struct WidgetArchiveMeta {
    QString pluginId;
    QString apiMinVersion;
    QStringList depends;
};

WidgetArchiveMeta inspectPlasmoidArchive(const QString &filePath) {
    WidgetArchiveMeta info;
    const QString absPath = QFileInfo(filePath).absoluteFilePath();
    const auto res = ShellRunner::runSync(
        QStringLiteral("bsdtar"),
        {QStringLiteral("-xOf"), absPath, QStringLiteral("metadata.json")},
        5000);
    if (!res.success() || res.stdOut.trimmed().isEmpty()) {
        return info;
    }

    const auto obj = QJsonDocument::fromJson(res.stdOut.toUtf8()).object();
    const auto kplugin = obj.value(QStringLiteral("KPlugin")).toObject();
    info.pluginId = kplugin.value(QStringLiteral("Id")).toString();
    info.apiMinVersion = obj.value(QStringLiteral("X-Plasma-API-Minimum-Version")).toString();

    const auto depsVal = obj.value(QStringLiteral("X-KDE-PluginInfo-Depends"));
    if (depsVal.isArray()) {
        for (const auto &d : depsVal.toArray()) {
            const QString dep = d.toString().trimmed();
            if (!dep.isEmpty()) info.depends.append(dep);
        }
    }
    return info;
}

bool isAppletInstalled(const QString &pluginId) {
    if (pluginId.isEmpty()) return false;
    const auto applets = KPackage::PackageLoader::self()->listPackages(QStringLiteral("Plasma/Applet"));
    for (const KPluginMetaData &meta : applets) {
        if (meta.pluginId() == pluginId) {
            return true;
        }
    }
    return false;
}

} // namespace

KdeWidgetsService::KdeWidgetsService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

QVector<PackageItem> KdeWidgetsService::listInstalledWidgets() const {
    QVector<PackageItem> items;
    const auto applets = KPackage::PackageLoader::self()->listPackages(QStringLiteral("Plasma/Applet"));
    for (const KPluginMetaData &meta : applets) {
        PackageItem item;
        item.id = meta.pluginId();
        item.name = meta.name().isEmpty() ? meta.pluginId() : meta.name();
        item.version = meta.version();
        item.description = meta.description();
        item.iconName = meta.iconName().isEmpty() ? QStringLiteral("plasma") : meta.iconName();
        item.source = QStringLiteral("kde_widget");
        const auto userRoot = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
            + QStringLiteral("/plasma/plasmoids/");
        item.repository = QFileInfo(meta.fileName()).absoluteFilePath().startsWith(userRoot)
            ? QStringLiteral("User widget") : QStringLiteral("System widget");
        item.installed = true;
        items.append(std::move(item));
    }
    return items;
}

void KdeWidgetsService::installWidgetArchive(const QString &filePath, std::function<void(bool)> done) {
    const QString absPath = QFileInfo(filePath).absoluteFilePath();
    const WidgetArchiveMeta meta = inspectPlasmoidArchive(absPath);
    if (!meta.apiMinVersion.isEmpty() && meta.apiMinVersion.startsWith(QLatin1Char('5'))) {
        emit m_runner->outputLine(
            QStringLiteral("Warning: This widget targets Plasma 5 (X-Plasma-API-Minimum-Version=%1) and may not work on Plasma 6.").arg(meta.apiMinVersion),
            true);
    }
    if (!meta.depends.isEmpty()) {
        emit m_runner->outputLine(
            QStringLiteral("Widget declared dependencies: %1").arg(meta.depends.join(QStringLiteral(", "))),
            false);
    }

    const bool alreadyInstalled = isAppletInstalled(meta.pluginId);
    const QString flag = alreadyInstalled ? QStringLiteral("-u") : QStringLiteral("-i");
    const QString label = alreadyInstalled
        ? QStringLiteral("Upgrade KDE Widget")
        : QStringLiteral("Install KDE Widget");

    m_runner->runStreaming(
        label,
        QStringLiteral("kpackagetool6"),
        {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), flag, absPath},
        [this, absPath, alreadyInstalled, done](bool ok, int) {
            if (!ok && !alreadyInstalled) {
                m_runner->runStreaming(
                    QStringLiteral("Upgrade KDE Widget (fallback)"),
                    QStringLiteral("kpackagetool6"),
                    {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), QStringLiteral("-u"), absPath},
                    [done](bool upgradeOk, int) { if (done) done(upgradeOk); });
                return;
            }
            if (done) done(ok);
        });
}

void KdeWidgetsService::removeWidget(const QString &pluginId, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Remove KDE Widget: %1").arg(pluginId),
        QStringLiteral("kpackagetool6"),
        {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), QStringLiteral("-r"), QStringLiteral("--"), pluginId},
        [done](bool ok, int) { if (done) done(ok); });
}

} // namespace ArchDeck
