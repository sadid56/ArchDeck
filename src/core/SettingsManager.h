#pragma once

#include <QObject>
#include <QSettings>

namespace ArchDeck {

class SettingsManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString aurHelper READ aurHelper WRITE setAurHelper NOTIFY settingsChanged)
    Q_PROPERTY(bool minimizeToTray READ minimizeToTray WRITE setMinimizeToTray NOTIFY settingsChanged)
    Q_PROPERTY(bool identifyAur READ identifyAur WRITE setIdentifyAur NOTIFY settingsChanged)
    Q_PROPERTY(bool enableSnap READ enableSnap WRITE setEnableSnap NOTIFY settingsChanged)
    Q_PROPERTY(bool enableFlatpak READ enableFlatpak WRITE setEnableFlatpak NOTIFY settingsChanged)
    Q_PROPERTY(bool autoCheckUpdates READ autoCheckUpdates WRITE setAutoCheckUpdates NOTIFY settingsChanged)

public:
    explicit SettingsManager(QObject *parent = nullptr);

    QString aurHelper() const;
    void setAurHelper(const QString &helper);

    bool minimizeToTray() const;
    void setMinimizeToTray(bool enabled);

    bool identifyAur() const;
    void setIdentifyAur(bool enabled);

    bool enableSnap() const;
    void setEnableSnap(bool enabled);

    bool enableFlatpak() const;
    void setEnableFlatpak(bool enabled);

    bool autoCheckUpdates() const;
    void setAutoCheckUpdates(bool enabled);

signals:
    void settingsChanged();

};

} // namespace ArchDeck
