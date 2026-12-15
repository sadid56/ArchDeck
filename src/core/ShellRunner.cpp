#include "ShellRunner.h"
#include <KAuth/Action>
#include <KAuth/ExecuteJob>
#include <QStandardPaths>
#include <QFile>
#include <QApplication>
#include <QDialog>
#include <QDialogButtonBox>
#include <QFontDatabase>
#include <QFrame>
#include <QGuiApplication>
#include <QHBoxLayout>
#include <QLabel>
#include <QPalette>
#include <QPushButton>
#include <QTimer>
#include <QVBoxLayout>
#include <qtermwidget.h>
#include <QProcessEnvironment>
#include <QTemporaryDir>
#include <QWindow>
#include <csignal>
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
    std::function<void()> onAbortRequested;
    void reject() override {
        if (!running) {
            QDialog::reject();
        } else if (onAbortRequested) {
            onAbortRequested();
        }
    }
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
trap 'true' INT
"$@"
code=$?
printf '%s' "$code" > "$result"
exit 0)");
    QStringList shellArgs{QStringLiteral("-c"), script, QStringLiteral("archdeck"), result, program};
    shellArgs.append(args);

    auto *dialog = new TransactionDialog;
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->setWindowModality(Qt::ApplicationModal);
    dialog->setWindowTitle(label);
    dialog->resize(880, 560);

    auto *layout = new QVBoxLayout(dialog);
    layout->setContentsMargins(16, 14, 16, 14);
    layout->setSpacing(12);

    auto *headerLayout = new QHBoxLayout();
    headerLayout->setSpacing(10);
    auto *titleBox = new QVBoxLayout();
    titleBox->setSpacing(2);
    auto *titleLabel = new QLabel(label, dialog);
    QFont titleFont = titleLabel->font();
    titleFont.setBold(true);
    titleFont.setPointSize(titleFont.pointSize() + 2);
    titleLabel->setFont(titleFont);
    auto *cmdLabel = new QLabel(program + QLatin1Char(' ') + args.join(QLatin1Char(' ')), dialog);
    cmdLabel->setStyleSheet(QStringLiteral("opacity: 0.65; font-family: monospace;"));
    cmdLabel->setWordWrap(true);
    titleBox->addWidget(titleLabel);
    titleBox->addWidget(cmdLabel);
    headerLayout->addLayout(titleBox, 1);

    auto *statusBadge = new QLabel(QStringLiteral("Running…"), dialog);
    statusBadge->setStyleSheet(QStringLiteral(
        "padding: 4px 10px; border-radius: 6px; font-weight: bold;"
        "background: palette(highlight); color: palette(highlighted-text);"
    ));
    headerLayout->addWidget(statusBadge, 0, Qt::AlignTop);
    layout->addLayout(headerLayout);

    auto *termFrame = new QFrame(dialog);
    termFrame->setFrameShape(QFrame::StyledPanel);
    termFrame->setStyleSheet(QStringLiteral(
        "QFrame { border: 1px solid palette(mid); border-radius: 8px; background: #1b1e20; padding: 4px; }"
    ));
    auto *termLayout = new QVBoxLayout(termFrame);
    termLayout->setContentsMargins(6, 6, 6, 6);

    QFont monoFont = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    if (!QFontInfo(monoFont).fixedPitch()) {
        const QStringList preferred = {
            QStringLiteral("JetBrains Mono"),
            QStringLiteral("Noto Sans Mono"),
            QStringLiteral("DejaVu Sans Mono"),
            QStringLiteral("Hack"),
            QStringLiteral("Liberation Mono")
        };
        const QStringList families = QFontDatabase::families();
        QString chosen;
        for (const QString &p : preferred) {
            if (families.contains(p) && QFontDatabase::isFixedPitch(p)) {
                chosen = p;
                break;
            }
        }
        if (chosen.isEmpty()) {
            for (const QString &f : families) {
                if (QFontDatabase::isFixedPitch(f)) {
                    chosen = f;
                    break;
                }
            }
        }
        if (!chosen.isEmpty()) {
            monoFont = QFont(chosen, 10);
        } else {
            monoFont.setStyleHint(QFont::TypeWriter);
            monoFont.setFixedPitch(true);
        }
    }
    if (monoFont.pointSize() <= 0) monoFont.setPointSize(10);

    const QFont savedAppFont = QApplication::font();
    QApplication::setFont(monoFont);
    auto *terminal = new QTermWidget(0, termFrame);
    QApplication::setFont(savedAppFont);
    terminal->setTerminalFont(monoFont);
    {
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("TERM"), QStringLiteral("xterm-256color"));
        env.insert(QStringLiteral("COLORTERM"), QStringLiteral("truecolor"));
        env.insert(QStringLiteral("CLICOLOR"), QStringLiteral("1"));
        env.insert(QStringLiteral("FORCE_COLOR"), QStringLiteral("1"));
        terminal->setEnvironment(env.toStringList());
    }

    const bool isDark = dialog->palette().color(QPalette::Window).lightness() < 128;
    const QStringList schemes = QTermWidget::availableColorSchemes();
    if (isDark) {
        if (schemes.contains(QStringLiteral("Breeze"))) {
            terminal->setColorScheme(QStringLiteral("Breeze"));
        } else if (schemes.contains(QStringLiteral("DarkPastels"))) {
            terminal->setColorScheme(QStringLiteral("DarkPastels"));
        } else {
            terminal->setColorScheme(QStringLiteral("WhiteOnBlack"));
        }
    } else {
        if (schemes.contains(QStringLiteral("Breeze"))) {
            terminal->setColorScheme(QStringLiteral("Breeze"));
        } else {
            terminal->setColorScheme(QStringLiteral("BlackOnWhite"));
        }
    }
    terminal->setScrollBarPosition(QTermWidget::ScrollBarRight);
    terminal->setShellProgram(QStringLiteral("/bin/sh"));
    terminal->setArgs(shellArgs);
    terminal->setAutoClose(true);
    termLayout->addWidget(terminal);
    layout->addWidget(termFrame, 1);

    auto *buttons = new QDialogButtonBox(QDialogButtonBox::Close, dialog);
    auto *sysTermBtn = buttons->addButton(QStringLiteral("Open in System Terminal"), QDialogButtonBox::ActionRole);
    auto *closeBtn = buttons->button(QDialogButtonBox::Close);
    closeBtn->setText(QStringLiteral("Abort"));
    layout->addWidget(buttons);

    connect(sysTermBtn, &QPushButton::clicked, dialog, [program, args]() {
        const QStringList candidates = {
            QStringLiteral("konsole"),
            QStringLiteral("kitty"),
            QStringLiteral("alacritty"),
            QStringLiteral("wezterm"),
            QStringLiteral("foot"),
            QStringLiteral("xterm")
        };
        for (const QString &term : candidates) {
            if (ShellRunner::commandExists(term)) {
                QStringList termArgs;
                if (term == QStringLiteral("konsole")) {
                    termArgs << QStringLiteral("--hold") << QStringLiteral("-e") << program << args;
                } else if (term == QStringLiteral("wezterm")) {
                    termArgs << QStringLiteral("start") << QStringLiteral("--") << program << args;
                } else {
                    termArgs << QStringLiteral("-e") << program << args;
                }
                QProcess::startDetached(term, termArgs);
                return;
            }
        }
    });

    auto abortFlag = std::make_shared<bool>(false);
    auto requestAbort = [dialog, terminal, closeBtn, statusBadge, abortFlag]() {
        if (!dialog->running) {
            dialog->close();
            return;
        }
        if (*abortFlag) {
            return;
        }
        *abortFlag = true;
        closeBtn->setEnabled(false);
        statusBadge->setText(QStringLiteral("Aborting…"));
        terminal->sendText(QStringLiteral("\x03"));
        const int pid = terminal->getShellPID();
        QTimer::singleShot(1500, dialog, [dialog, pid]() {
            if (dialog->running && pid > 0) {
                ::kill(-pid, SIGTERM);
                ::kill(pid, SIGTERM);
            }
        });
    };
    dialog->onAbortRequested = requestAbort;
    connect(buttons, &QDialogButtonBox::rejected, dialog, requestAbort);
    connect(terminal, &QTermWidget::finished, this, [this, dialog, closeBtn, statusBadge, temp, result, label, done, abortFlag]() {
        QFile file(result);
        const bool ok = file.open(QIODevice::ReadOnly) && file.readAll() == "0";
        dialog->running = false;
        closeBtn->setText(QStringLiteral("Close"));
        closeBtn->setEnabled(true);
        setRunning(false);
        const auto message = *abortFlag ? QStringLiteral("Aborted") : (ok ? QStringLiteral("Completed") : QStringLiteral("Failed or interrupted"));
        statusBadge->setText(message);
        statusBadge->setStyleSheet(ok && !*abortFlag
            ? QStringLiteral("padding: 4px 10px; border-radius: 6px; font-weight: bold; background: #27ae60; color: white;")
            : QStringLiteral("padding: 4px 10px; border-radius: 6px; font-weight: bold; background: #da4453; color: white;"));
        dialog->setWindowTitle(label + QStringLiteral(" — ") + message);
        emit taskFinished(label, ok && !*abortFlag, message);
        if (done) done(ok && !*abortFlag);
        if (*abortFlag) {
            dialog->close();
        } else if (ok) {
            QTimer::singleShot(1200, dialog, &QDialog::close);
        }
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
    if (QWindow *win = QGuiApplication::focusWindow()) {
        action.setParentWindow(win);
    } else if (!QGuiApplication::topLevelWindows().isEmpty()) {
        action.setParentWindow(QGuiApplication::topLevelWindows().first());
    }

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
