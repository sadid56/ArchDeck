#pragma once

#include "ShellRunner.h"
#include <QThreadPool>

namespace ArchDeck {
class SystemTools : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString report READ report NOTIFY reportChanged)
public:
    explicit SystemTools(ShellRunner *runner, QObject *parent);
    ~SystemTools() override;
    QString report() const { return m_report; }
    Q_INVOKABLE void inspect(const QString &topic, const QString &unit, bool user);
    Q_INVOKABLE void serviceAction(const QString &action, const QString &unit, bool user);
    Q_INVOKABLE void openSettings(const QString &module);
    Q_INVOKABLE void flatpakRemote(bool add, const QString &name, const QString &url, bool user);
    Q_INVOKABLE QString loadConfig();
    Q_INVOKABLE void saveConfig(const QString &content);
    Q_INVOKABLE void manage(const QString &action, const QString &target);
signals:
    void reportChanged();
private:
    QString m_report;
    QByteArray m_originalConfig;
    ShellRunner *m_runner;
    QThreadPool m_pool;
    quint64 m_generation = 0;
};
}
