#include "SettingsManager.h"

namespace ArchDeck {

SettingsManager::SettingsManager(QObject *parent)
    : QObject(parent)
    , m_settings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")) {}

QString SettingsManager::aurHelper() const {
    return m_settings.value(QStringLiteral("aurHelper"), QStringLiteral("yay")).toString();
}

void SettingsManager::setAurHelper(const QString &helper) {
    if (aurHelper() == helper) return;
    m_settings.setValue(QStringLiteral("aurHelper"), helper);
    emit settingsChanged();
}

bool SettingsManager::minimizeToTray() const {
    return m_settings.value(QStringLiteral("minimizeToTray"), true).toBool();
}

void SettingsManager::setMinimizeToTray(bool enabled) {
    if (minimizeToTray() == enabled) return;
    m_settings.setValue(QStringLiteral("minimizeToTray"), enabled);
    emit settingsChanged();
}

bool SettingsManager::enableSnap() const {
    return m_settings.value(QStringLiteral("enableSnap"), true).toBool();
}

void SettingsManager::setEnableSnap(bool enabled) {
    if (enableSnap() == enabled) return;
    m_settings.setValue(QStringLiteral("enableSnap"), enabled);
    emit settingsChanged();
}

bool SettingsManager::enableFlatpak() const {
    return m_settings.value(QStringLiteral("enableFlatpak"), true).toBool();
}

void SettingsManager::setEnableFlatpak(bool enabled) {
    if (enableFlatpak() == enabled) return;
    m_settings.setValue(QStringLiteral("enableFlatpak"), enabled);
    emit settingsChanged();
}

bool SettingsManager::autoCheckUpdates() const {
    return m_settings.value(QStringLiteral("autoCheckUpdates"), true).toBool();
}

void SettingsManager::setAutoCheckUpdates(bool enabled) {
    if (autoCheckUpdates() == enabled) return;
    m_settings.setValue(QStringLiteral("autoCheckUpdates"), enabled);
    emit settingsChanged();
}

} // namespace ArchDeck
