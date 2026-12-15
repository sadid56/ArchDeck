#pragma once

#include "core/ShellRunner.h"
#include <QObject>
#include <QVariantMap>

namespace ArchDeck {

class SecurityService : public QObject {
    Q_OBJECT

public:
    explicit SecurityService(QObject *parent = nullptr);

    QVariantMap runSecurityAudit() const;
};

} // namespace ArchDeck
