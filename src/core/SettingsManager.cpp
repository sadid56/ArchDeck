#include "SettingsManager.h"
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>

namespace ArchDeck {

SettingsManager::SettingsManager(QObject *parent)
    : QObject(parent) {}

QString SettingsManager::aurHelper() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("aurHelper"), QStringLiteral("yay")).toString();
}

void SettingsManager::setAurHelper(const QString &helper) {
    if (aurHelper() == helper) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("aurHelper"), helper);
    emit settingsChanged();
}

bool SettingsManager::minimizeToTray() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("minimizeToTray"), true).toBool();
}

void SettingsManager::setMinimizeToTray(bool enabled) {
    if (minimizeToTray() == enabled) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("minimizeToTray"), enabled);
    emit settingsChanged();
}

bool SettingsManager::identifyAur() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("identifyAur"), false).toBool();
}
void SettingsManager::setIdentifyAur(bool enabled) {
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("identifyAur"), enabled);
    emit settingsChanged();
}

bool SettingsManager::enableFlatpak() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("enableFlatpak"), true).toBool();
}

void SettingsManager::setEnableFlatpak(bool enabled) {
    if (enableFlatpak() == enabled) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("enableFlatpak"), enabled);
    emit settingsChanged();
}

bool SettingsManager::autoCheckUpdates() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("autoCheckUpdates"), true).toBool();
}

void SettingsManager::setAutoCheckUpdates(bool enabled) {
    if (autoCheckUpdates() == enabled) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("autoCheckUpdates"), enabled);
    emit settingsChanged();
}

int SettingsManager::updateIntervalHours() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("updateIntervalHours"), 6).toInt();
}

void SettingsManager::setUpdateIntervalHours(int hours) {
    if (updateIntervalHours() == hours) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("updateIntervalHours"), hours);
    emit settingsChanged();
}

namespace {
QString autostartDesktopPath() {
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/autostart/archdeck.desktop");
}
} // namespace

bool SettingsManager::autoStartInTray() const {
    return QFile::exists(autostartDesktopPath());
}

void SettingsManager::setAutoStartInTray(bool enabled) {
    const QString path = autostartDesktopPath();
    if (enabled == QFile::exists(path)) return;

    if (enabled) {
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile file(path);
        if (file.open(QIODevice::WriteOnly | QIODevice::Text)) {
            QTextStream out(&file);
            out << "[Desktop Entry]\n"
                << "Type=Application\n"
                << "Name=ArchDeck\n"
                << "Comment=Unified Package & Application Manager for Arch Linux / KDE Plasma\n"
                << "Exec=archdeck --tray\n"
                << "Icon=archdeck\n"
                << "Terminal=false\n"
                << "X-KDE-autostart-after=panel\n";
        }
    } else {
        QFile::remove(path);
    }
    emit settingsChanged();
}

QString SettingsManager::trayIconStyle() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("trayIconStyle"), QStringLiteral("white")).toString();
}

void SettingsManager::setTrayIconStyle(const QString &style) {
    if (trayIconStyle() == style) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("trayIconStyle"), style);
    emit settingsChanged();
}

QString SettingsManager::customTrayIconPath() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("customTrayIconPath")).toString();
}

void SettingsManager::setCustomTrayIconPath(const QString &path) {
    const QUrl url(path);
    const QString clean = url.isLocalFile() ? url.toLocalFile() : path;
    if (customTrayIconPath() == clean) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("customTrayIconPath"), clean);
    emit settingsChanged();
}

QString SettingsManager::lastReadNewsLink() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck"))
        .value(QStringLiteral("lastReadNewsLink"))
        .toString();
}

void SettingsManager::markNewsAsRead(const QString &link) {
    if (link.isEmpty() || lastReadNewsLink() == link) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck"))
        .setValue(QStringLiteral("lastReadNewsLink"), link);
    emit settingsChanged();
}

} // namespace ArchDeck
