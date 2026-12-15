#pragma once

#include "core/PackageItem.h"
#include "core/ShellRunner.h"
#include <QObject>
#include <QVector>
#include <functional>

namespace ArchDeck {

class FlatpakService : public QObject {
    Q_OBJECT

public:
    explicit FlatpakService(ShellRunner *runner, QObject *parent = nullptr);

    bool isAvailable() const;
    QVector<PackageItem> listInstalled() const;
    QVector<PackageItem> search(const QString &query) const;
    QVector<PackageItem> checkUpdates(QString &status) const;

    void install(const QString &appId, std::function<void(bool)> done = nullptr);
    void remove(const QString &appId, std::function<void(bool)> done = nullptr);
    void updateAll(std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
