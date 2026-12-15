#pragma once

#include "core/PackageItem.h"
#include "core/ShellRunner.h"
#include <QObject>
#include <QVector>
#include <functional>

namespace ArchDeck {

class FirmwareService : public QObject {
    Q_OBJECT

public:
    explicit FirmwareService(ShellRunner *runner, QObject *parent = nullptr);

    bool isAvailable() const;
    QVector<PackageItem> checkUpdates(QString &status) const;
    void updateFirmware(const QString &device, std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
