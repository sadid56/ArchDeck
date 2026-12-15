#pragma once

#include "core/ShellRunner.h"
#include "core/PackageItem.h"
#include <QVector>
#include <QObject>
#include <functional>

namespace ArchDeck {

class TarballService : public QObject {
    Q_OBJECT

public:
    explicit TarballService(ShellRunner *runner, QObject *parent = nullptr);

    QVector<PackageItem> listInstalled() const;
    bool remove(const QString &id) const;
    void installTarball(const QString &archivePath, std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
