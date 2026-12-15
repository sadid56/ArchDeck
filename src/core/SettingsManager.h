#pragma once

#include <QObject>
#include <QSettings>

namespace ArchDeck {

class SettingsManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString aurHelper READ aurHelper WRITE setAurHelper NOTIFY settingsChanged)
    Q_PROPERTY(bool minimizeToTray READ minimizeToTray WRITE setMinimizeToTray NOTIFY settingsChanged)
    Q_PROPERTY(bool identifyAur READ identifyAur WRITE setIdentifyAur NOTIFY settingsChanged)
    Q_PROPERTY(bool enableFlatpak READ enableFlatpak WRITE setEnableFlatpak NOTIFY settingsChanged)
    Q_PROPERTY(bool autoCheckUpdates READ autoCheckUpdates WRITE setAutoCheckUpdates NOTIFY settingsChanged)
    Q_PROPERTY(int updateIntervalHours READ updateIntervalHours WRITE setUpdateIntervalHours NOTIFY settingsChanged)
    Q_PROPERTY(bool autoStartInTray READ autoStartInTray WRITE setAutoStartInTray NOTIFY settingsChanged)
    Q_PROPERTY(QString trayIconStyle READ trayIconStyle WRITE setTrayIconStyle NOTIFY settingsChanged)
    Q_PROPERTY(QString customTrayIconPath READ customTrayIconPath WRITE setCustomTrayIconPath NOTIFY settingsChanged)

public:
    explicit SettingsManager(QObject *parent = nullptr);

    QString aurHelper() const;
    void setAurHelper(const QString &helper);

    bool minimizeToTray() const;
    void setMinimizeToTray(bool enabled);

    bool identifyAur() const;
    void setIdentifyAur(bool enabled);

    bool enableFlatpak() const;
    void setEnableFlatpak(bool enabled);

    bool autoCheckUpdates() const;
    void setAutoCheckUpdates(bool enabled);

    int updateIntervalHours() const;
    void setUpdateIntervalHours(int hours);

    bool autoStartInTray() const;
    void setAutoStartInTray(bool enabled);

    QString trayIconStyle() const;
    void setTrayIconStyle(const QString &style);

    QString customTrayIconPath() const;
    void setCustomTrayIconPath(const QString &path);

    QString lastReadNewsLink() const;
    Q_INVOKABLE void markNewsAsRead(const QString &link);

signals:
    void settingsChanged();

};

} // namespace ArchDeck
