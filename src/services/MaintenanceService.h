#pragma once

#include "core/ShellRunner.h"
#include <QObject>
#include <QVariantMap>
#include <functional>

namespace ArchDeck {

class MaintenanceService : public QObject {
    Q_OBJECT

public:
    explicit MaintenanceService(ShellRunner *runner, QObject *parent = nullptr);

    QVariantMap fetchSystemHealth() const;
    void runTask(const QString &taskId, std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
