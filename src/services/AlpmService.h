#pragma once

#include "core/PackageItem.h"
#include "core/ShellRunner.h"
#include <QObject>
#include <QVector>
#include <functional>

namespace ArchDeck {

class AlpmService : public QObject {
    Q_OBJECT

public:
    explicit AlpmService(ShellRunner *runner, QObject *parent = nullptr);

    QVector<PackageItem> listInstalled() const;
    QVector<PackageItem> listSync() const;
    QVector<PackageItem> searchSync(const QString &query) const;
    QVector<PackageItem> checkUpdates(QString &status) const;
    QStringList requiredBy(const QString &pkgName) const;
    QStringList dependsOn(const QString &pkgName) const;
    QStringList installedFiles(const QString &pkgName) const;

    void installPackages(const QStringList &packages, std::function<void(bool)> done = nullptr);
    void installLocalPackage(const QString &filePath, std::function<void(bool)> done = nullptr);
    void removePackages(const QStringList &packages, std::function<void(bool)> done = nullptr);
    void upgradeSystem(std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
