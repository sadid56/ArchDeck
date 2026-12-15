#pragma once

#include <QString>
#include <QStringList>
#include <QMetaType>

namespace ArchDeck {

enum class PackageSource {
    Pacman,
    Aur,
    Flatpak,
    Snap,
    AppImage,
    Tarball,
    Firmware,
    KdeWidget
};

struct PackageItem {
    Q_GADGET
    Q_PROPERTY(QString id MEMBER id)
    Q_PROPERTY(QString name MEMBER name)
    Q_PROPERTY(QString version MEMBER version)
    Q_PROPERTY(QString newVersion MEMBER newVersion)
    Q_PROPERTY(QString description MEMBER description)
    Q_PROPERTY(QString source MEMBER source)
    Q_PROPERTY(QString iconName MEMBER iconName)
    Q_PROPERTY(QString repository MEMBER repository)
    Q_PROPERTY(QString url MEMBER url)
    Q_PROPERTY(qint64 installedSizeBytes MEMBER installedSizeBytes)
    Q_PROPERTY(bool installed MEMBER installed)
    Q_PROPERTY(bool hasUpdate MEMBER hasUpdate)
    Q_PROPERTY(bool isExplicit MEMBER isExplicit)
    Q_PROPERTY(QStringList dependsOn MEMBER dependsOn)
    Q_PROPERTY(QStringList requiredBy MEMBER requiredBy)

public:
    QString id;
    QString name;
    QString version;
    QString newVersion;
    QString description;
    QString source; // "pacman", "aur", "flatpak", "snap", "appimage", "tarball", "firmware", "kde_widget"
    QString iconName = QStringLiteral("package-x-generic");
    QString repository;
    QString installation;
    QString url;
    qint64 installedSizeBytes = 0;
    bool installed = false;
    bool hasUpdate = false;
    bool isExplicit = true;
    QStringList dependsOn;
    QStringList requiredBy;

    QString formattedSize() const;
};

} // namespace ArchDeck

Q_DECLARE_METATYPE(ArchDeck::PackageItem)
