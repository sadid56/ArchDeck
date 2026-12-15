#pragma once

#include "core/PackageItem.h"
#include "core/ShellRunner.h"
#include <QNetworkAccessManager>
#include <QObject>
#include <QHash>
#include <QVariantMap>
#include <QVector>
#include <functional>

namespace ArchDeck {

class KdeWidgetsService : public QObject {
    Q_OBJECT

public:
    explicit KdeWidgetsService(ShellRunner *runner, QObject *parent = nullptr);

    QVector<PackageItem> listInstalledWidgets() const;
    QVariantMap storeDetails(const QString &widgetId) const;
    void fetchStoreWidgets(QNetworkAccessManager &network,
                           const QString &query,
                           int page,
                           int pageSize,
                           std::function<void(QVector<PackageItem> items, bool hasMore, QString error)> done);
    void installStoreWidget(QNetworkAccessManager &network,
                            const QString &downloadUrl,
                            const QString &name,
                            std::function<void(bool)> done = nullptr);
    void installWidgetArchive(const QString &filePath, std::function<void(bool)> done = nullptr);
    void removeWidget(const QString &pluginId, std::function<void(bool)> done = nullptr);

private:
    ShellRunner *m_runner;
    QString m_plasma6CategoryId;
    QHash<QString, QVariantMap> m_storeMetadata;
};

} // namespace ArchDeck
