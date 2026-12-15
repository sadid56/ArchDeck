#pragma once

#include "core/PackageItem.h"
#include "core/SettingsManager.h"
#include "core/ShellRunner.h"
#include <QObject>
#include <QVector>
#include <functional>

namespace ArchDeck {

class AurService : public QObject {
    Q_OBJECT

public:
    explicit AurService(ShellRunner *runner, SettingsManager *settings, QObject *parent = nullptr);

    QString activeHelper() const;
    QString fetchPkgbuild(const QString &pkgName) const;
    void identifyForeignPackages(QVector<PackageItem> &packages) const;
    QVector<PackageItem> searchAur(const QString &query) const;
    QVector<PackageItem> checkUpdates(QString &status) const;

    void installPackage(const QString &pkgName, std::function<void(bool)> done = nullptr);
    void removePackage(const QString &pkgName, std::function<void(bool)> done = nullptr);
    void upgradeAll(std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
    SettingsManager *m_settings;
};

} // namespace ArchDeck
