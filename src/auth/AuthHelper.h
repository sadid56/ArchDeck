#pragma once

#include <KAuth/ActionReply>
#include <QObject>
#include <QVariantMap>

class AuthHelper : public QObject {
    Q_OBJECT

public Q_SLOTS:
    KAuth::ActionReply saveconfig(const QVariantMap &args);
    KAuth::ActionReply maintenance(const QVariantMap &args);
};
