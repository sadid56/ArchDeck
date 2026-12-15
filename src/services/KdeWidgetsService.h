#pragma once

#include "core/PackageItem.h"
#include "core/ShellRunner.h"
#include <QObject>
#include <QVector>
#include <functional>

namespace ArchDeck {

class KdeWidgetsService : public QObject {
    Q_OBJECT

public:
    explicit KdeWidgetsService(ShellRunner *runner, QObject *parent = nullptr);

    QVector<PackageItem> listInstalledWidgets() const;
    void installWidgetArchive(const QString &filePath, std::function<void(bool)> done = nullptr);
    void removeWidget(const QString &pluginId, std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
};

} // namespace ArchDeck
