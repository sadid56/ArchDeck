#include "SettingsManager.h"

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

bool SettingsManager::enableSnap() const {
    return QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).value(QStringLiteral("enableSnap"), true).toBool();
}

void SettingsManager::setEnableSnap(bool enabled) {
    if (enableSnap() == enabled) return;
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("enableSnap"), enabled);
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

} // namespace ArchDeck
