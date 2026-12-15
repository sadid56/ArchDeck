#include "ShellRunner.h"
#include <KAuth/Action>
#include <KAuth/ExecuteJob>
#include <QStandardPaths>
#include <QFile>
#include <QTemporaryDir>
#include <memory>

namespace ArchDeck {

ShellRunner::ShellRunner(QObject *parent)
    : QObject(parent) {}

CommandResult ShellRunner::runSync(const QString &program,
                                   const QStringList &args,
                                   int timeoutMs) {
    QProcess proc;
    proc.start(program, args);
    if (!proc.waitForStarted(5000)) {
        return {-1, {}, QStringLiteral("Failed to start ") + program};
    }
    if (!proc.waitForFinished(timeoutMs)) {
        proc.kill();
        return {-1, QString::fromUtf8(proc.readAllStandardOutput()), QStringLiteral("Command timed out")};
    }
    return {
        proc.exitStatus() == QProcess::NormalExit ? proc.exitCode() : -1,
        QString::fromUtf8(proc.readAllStandardOutput()),
        QString::fromUtf8(proc.readAllStandardError())
    };
}

bool ShellRunner::commandExists(const QString &binary) {
    return !QStandardPaths::findExecutable(binary).isEmpty();
}

// Konsole owns the TTY so native transaction previews, password prompts and
// provider choices remain interactive. Its exit status is not the child's.
void ShellRunner::runInteractive(const QString &label, const QString &program, const QStringList &args,
                                 std::function<void(bool)> done) {
    auto temp = std::make_shared<QTemporaryDir>();
    if (!temp->isValid()) {
        emit taskFinished(label, false, QStringLiteral("Cannot create transaction status directory."));
        if (done) done(false);
        return;
    }
    const QString result = temp->filePath(QStringLiteral("result"));
    const QString script = QStringLiteral(R"(result=$1
shift
"$@"
code=$?
printf '%s' "$code" > "$result"
printf '\nPress Enter to close. '
read -r answer
exit "$code")");
    QStringList terminalArgs{QStringLiteral("--separate"), QStringLiteral("--nofork"), QStringLiteral("-e"),
        QStringLiteral("/bin/sh"), QStringLiteral("-c"), script, QStringLiteral("archdeck"), result, program};
    terminalArgs.append(args);
    runStreaming(label, QStringLiteral("konsole"), terminalArgs,
        [this, label, temp, result, done](bool ok, int) {
            QFile file(result);
            const bool success = ok && file.open(QIODevice::ReadOnly) && file.readAll() == "0";
            if (ok && !success) emit taskFinished(label, false, QStringLiteral("Transaction failed or was interrupted."));
            if (done) done(success);
        });
}

void ShellRunner::runStreaming(const QString &taskLabel,
                               const QString &program,
                               const QStringList &args,
                               std::function<void(bool, int)> onFinished) {
    if (m_running) {
        emit outputLine(QStringLiteral("Another task is already running."), true);
        if (onFinished) onFinished(false, -1);
        return;
    }

    setRunning(true, taskLabel);
    emit taskStarted(taskLabel);
    emit outputLine(QStringLiteral("$ %1 %2").arg(program, args.join(QLatin1Char(' '))), false);

    m_process = new QProcess(this);
    connect(m_process, &QProcess::readyReadStandardOutput, this, [this]() {
        const auto lines = QString::fromUtf8(m_process->readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        for (const auto &line : lines) {
            emit outputLine(line, false);
        }
    });
    connect(m_process, &QProcess::readyReadStandardError, this, [this]() {
        const auto lines = QString::fromUtf8(m_process->readAllStandardError()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        for (const auto &line : lines) {
            emit outputLine(line, true);
        }
    });
    auto *process = m_process;
    auto finish = [this, process, taskLabel, onFinished](bool ok, int code, const QString &message) {
        if (m_process != process) return;
        m_process = nullptr;
        process->deleteLater();
        if (!ok) emit outputLine(message, true);
        setRunning(false);
        emit taskFinished(taskLabel, ok, message);
        if (onFinished) onFinished(ok, code);
    };
    connect(process, &QProcess::errorOccurred, this, [process, finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) finish(false, -1, process->errorString());
    });
    connect(process, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) {
        const bool ok = status == QProcess::NormalExit && code == 0;
        finish(ok, code, ok ? QStringLiteral("Completed") : QStringLiteral("Failed (exit %1)").arg(code));
    });

    m_process->start(program, args);
}

void ShellRunner::runPrivilegedKAuth(const QString &taskLabel,
                                     const QString &actionId,
                                     const QVariantMap &args,
                                     std::function<void(bool, const QString &)> onFinished) {
    if (m_running) {
        emit outputLine(QStringLiteral("Another task is already running."), true);
        if (onFinished) onFinished(false, QStringLiteral("Busy"));
        return;
    }

    setRunning(true, taskLabel);
    emit taskStarted(taskLabel);
    emit outputLine(QStringLiteral("[KAuth] Requesting authorization: %1").arg(actionId), false);

    KAuth::Action action(actionId);
    action.setHelperId(QStringLiteral("org.archdeck.auth"));
    action.setArguments(args);

    auto *job = action.execute();
    connect(job, &KAuth::ExecuteJob::newData, this, [this](const QVariantMap &data) {
        if (data.contains(QStringLiteral("line"))) {
            emit outputLine(data.value(QStringLiteral("line")).toString(),
                            data.value(QStringLiteral("isError")).toBool());
        }
    });
    connect(job, &KJob::result, this, [this, taskLabel, job, onFinished]() {
        const bool ok = (job->error() == 0);
        const QString errMsg = ok ? QString() : job->errorString();
        if (!ok) {
            emit outputLine(errMsg, true);
        }
        setRunning(false);
        emit taskFinished(taskLabel, ok, ok ? QStringLiteral("Completed") : errMsg);
        if (onFinished) onFinished(ok, errMsg);
    });
    job->start();
}

void ShellRunner::setRunning(bool running, const QString &taskLabel) {
    m_running = running;
    m_currentTask = taskLabel;
    emit runningChanged();
    emit currentTaskChanged();
}

} // namespace ArchDeck
