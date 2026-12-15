#include "ShellRunner.h"
#include <KAuth/Action>
#include <KAuth/ExecuteJob>
#include <QStandardPaths>
#include <QFile>
#include <QDialog>
#include <QDialogButtonBox>
#include <QVBoxLayout>
#include <qtermwidget.h>
#include <QProcessEnvironment>
#include <QTemporaryDir>
#include <memory>

namespace ArchDeck {

ShellRunner::ShellRunner(QObject *parent)
    : QObject(parent) {}

CommandResult ShellRunner::runSync(const QString &program,
                                   const QStringList &args,
                                   int timeoutMs) {
    QProcess proc;
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    proc.setProcessEnvironment(env);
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

namespace {
class TransactionDialog final : public QDialog {
public:
    bool running = true;
    void reject() override { if (!running) QDialog::reject(); }
};
}

void ShellRunner::runInteractive(const QString &label, const QString &program, const QStringList &args,
                                 std::function<void(bool)> done) {
    if (m_running) {
        emit outputLine(QStringLiteral("Another task is already running."), true);
        if (done) done(false);
        return;
    }
    auto temp = std::make_shared<QTemporaryDir>();
    if (!temp->isValid()) {
        emit taskFinished(label, false, QStringLiteral("Cannot create transaction status directory."));
        if (done) done(false);
        return;
    }
    const QString result = temp->filePath(QStringLiteral("result"));
    // Arguments travel separately from this fixed script, including through sudo.
    const QString script = QStringLiteral(R"(result=$1
shift
"$@"
code=$?
printf '%s' "$code" > "$result"
exit "$code")");
    QStringList shellArgs{QStringLiteral("-c"), script, QStringLiteral("archdeck"), result, program};
    shellArgs.append(args);

    auto *dialog = new TransactionDialog;
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->setWindowModality(Qt::ApplicationModal);
    dialog->setWindowTitle(label);
    dialog->resize(840, 540);
    auto *layout = new QVBoxLayout(dialog);
    auto *terminal = new QTermWidget(0, dialog);
    terminal->setShellProgram(QStringLiteral("/bin/sh"));
    terminal->setArgs(shellArgs);
    terminal->setAutoClose(true);
    layout->addWidget(terminal);
    auto *buttons = new QDialogButtonBox(QDialogButtonBox::Close, dialog);
    buttons->setEnabled(false);
    layout->addWidget(buttons);
    connect(buttons, &QDialogButtonBox::rejected, dialog, &QDialog::close);
    connect(terminal, &QTermWidget::finished, this, [this, dialog, buttons, temp, result, label, done]() {
        QFile file(result);
        const bool ok = file.open(QIODevice::ReadOnly) && file.readAll() == "0";
        dialog->running = false;
        buttons->setEnabled(true);
        setRunning(false);
        const auto message = ok ? QStringLiteral("Completed") : QStringLiteral("Failed or interrupted");
        dialog->setWindowTitle(label + QStringLiteral(" — ") + message);
        emit taskFinished(label, ok, message);
        if (done) done(ok);
    });
    setRunning(true, label);
    emit taskStarted(label);
    emit outputLine(program + QLatin1Char(' ') + args.join(QLatin1Char(' ')), false);
    dialog->show();
    terminal->setFocus();
    terminal->startShellProgram();
}

void ShellRunner::runStreaming(const QString &taskLabel,
                               const QString &program,
                               const QStringList &args,
                               std::function<void(bool, int)> onFinished,
                               std::function<QString()> finalize) {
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
    auto finish = [this, process, taskLabel, onFinished, finalize](bool ok, int code, QString message) {
        if (m_process != process) return;
        if (ok && finalize) {
            const auto error = finalize();
            if (!error.isEmpty()) { ok = false; code = -1; message = error; }
        }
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
