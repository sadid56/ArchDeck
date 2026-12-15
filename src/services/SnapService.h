#pragma once

#include "core/PackageItem.h"
#include "core/ShellRunner.h"
#include <QObject>
#include <QVector>
#include <functional>

namespace ArchDeck {

class SnapService : public QObject {
    Q_OBJECT

public:
    explicit SnapService(ShellRunner *runner, QObject *parent = nullptr);

    bool isAvailable() const;
    QVector<PackageItem> listInstalled() const;
    QVector<PackageItem> search(const QString &query) const;

    void install(const QString &snapName, std::function<void(bool)> done = nullptr);
    void remove(const QString &snapName, std::function<void(bool)> done = nullptr);
    void refreshAll(std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
