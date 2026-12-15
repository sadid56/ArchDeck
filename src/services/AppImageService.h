#pragma once

#include "core/PackageItem.h"
#include <QObject>
#include <QVector>

namespace ArchDeck {

class AppImageService : public QObject {
    Q_OBJECT

public:
    explicit AppImageService(QObject *parent = nullptr);

    QString applicationsDir() const;
    QVector<PackageItem> listInstalled() const;
    bool installAppImage(const QString &sourcePath, QString *errorOut = nullptr) const;
    bool removeAppImage(const QString &name, QString *errorOut = nullptr) const;
};

} // namespace ArchDeck
