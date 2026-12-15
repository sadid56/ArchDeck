#pragma once

#include <KAuth/ActionReply>
#include <QObject>
#include <QVariantMap>

class AuthHelper : public QObject {
    Q_OBJECT

public Q_SLOTS:
    KAuth::ActionReply maintenance(const QVariantMap &args);
};
