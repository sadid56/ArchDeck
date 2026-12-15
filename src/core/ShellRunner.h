#pragma once

#include <QObject>
#include <QProcess>
#include <QString>
#include <QStringList>
#include <functional>

namespace ArchDeck {

struct CommandResult {
    int exitCode = -1;
    QString stdOut;
    QString stdErr;
    bool success() const { return exitCode == 0; }
};

class ShellRunner : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool running READ isRunning NOTIFY runningChanged)
    Q_PROPERTY(QString currentTask READ currentTask NOTIFY currentTaskChanged)

public:
    explicit ShellRunner(QObject *parent = nullptr);

    bool isRunning() const { return m_running; }
    QString currentTask() const { return m_currentTask; }

    static CommandResult runSync(const QString &program,
                                 const QStringList &args,
                                 int timeoutMs = 30000);

    static bool commandExists(const QString &binary);

    void runInteractive(const QString &label, const QString &program, const QStringList &args,
                        std::function<void(bool)> done = nullptr);

    void runStreaming(const QString &taskLabel,
                      const QString &program,
                      const QStringList &args,
                      std::function<void(bool ok, int exitCode)> onFinished = nullptr,
                      std::function<QString()> finalize = {});

    void runPrivilegedKAuth(const QString &taskLabel,
                            const QString &actionId,
                            const QVariantMap &args,
                            std::function<void(bool ok, const QString &error)> onFinished = nullptr);



signals:
    void runningChanged();
    void currentTaskChanged();
    void outputLine(const QString &line, bool isError);
    void taskStarted(const QString &taskLabel);
    void taskFinished(const QString &taskLabel, bool success, const QString &message);

private:
    void setRunning(bool running, const QString &taskLabel = {});

    QProcess *m_process = nullptr;
    bool m_running = false;
    QString m_currentTask;
};

} // namespace ArchDeck
