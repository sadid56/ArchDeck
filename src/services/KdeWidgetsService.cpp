#include "KdeWidgetsService.h"
#include <KPackage/PackageLoader>
#include <KPluginMetaData>
#include <QStandardPaths>
#include <QFileInfo>
#include <QDir>

namespace ArchDeck {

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
    m_runner->runStreaming(
        QStringLiteral("Install KDE Widget"),
        QStringLiteral("kpackagetool6"),
        {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), QStringLiteral("-i"), filePath},
        [done](bool ok, int) { if (done) done(ok); });
}

void KdeWidgetsService::removeWidget(const QString &pluginId, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Remove KDE Widget: %1").arg(pluginId),
        QStringLiteral("kpackagetool6"),
        {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), QStringLiteral("-r"), pluginId},
        [done](bool ok, int) { if (done) done(ok); });
}

} // namespace ArchDeck
