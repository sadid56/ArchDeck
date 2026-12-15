#include "AuthHelper.h"
#include <KAuth/HelperSupport>
#include <QProcess>
#include <QSaveFile>
#include <QTemporaryFile>
#include <QFileInfo>
#include <QDateTime>
#include <QLockFile>

namespace {

KAuth::ActionReply runStreamingCommand(const QString &program, const QStringList &args) {
    QProcess proc;
    proc.start(program, args);
    if (!proc.waitForStarted(5000)) {
        auto reply = KAuth::ActionReply::HelperErrorReply();
        reply.setErrorDescription(QStringLiteral("Failed to start ") + program);
        return reply;
    }

    while (proc.state() != QProcess::NotRunning) {
        proc.waitForReadyRead(100);
        const auto out = QString::fromUtf8(proc.readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        for (const auto &line : out) {
            KAuth::HelperSupport::progressStep({
                {QStringLiteral("line"), line},
                {QStringLiteral("isError"), false}
            });
        }
        const auto err = QString::fromUtf8(proc.readAllStandardError()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        for (const auto &line : err) {
            KAuth::HelperSupport::progressStep({
                {QStringLiteral("line"), line},
                {QStringLiteral("isError"), true}
            });
        }
        if (KAuth::HelperSupport::isStopped()) {
            proc.terminate();
            break;
        }
    }

    proc.waitForFinished(-1);
    const auto remOut = QString::fromUtf8(proc.readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto &line : remOut) {
        KAuth::HelperSupport::progressStep({{QStringLiteral("line"), line}, {QStringLiteral("isError"), false}});
    }
    const auto remErr = QString::fromUtf8(proc.readAllStandardError()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const auto &line : remErr) {
        KAuth::HelperSupport::progressStep({{QStringLiteral("line"), line}, {QStringLiteral("isError"), true}});
    }

    if (proc.exitStatus() != QProcess::NormalExit || proc.exitCode() != 0) {
        auto reply = KAuth::ActionReply::HelperErrorReply();
        reply.setErrorDescription(QStringLiteral("Command exited with code %1").arg(proc.exitCode()));
        return reply;
    }
    return KAuth::ActionReply::SuccessReply();
}

} // namespace

KAuth::ActionReply AuthHelper::maintenance(const QVariantMap &args) {
    const QString task = args.value(QStringLiteral("task")).toString();

    if (task == QStringLiteral("clear_cache")) {
        return runStreamingCommand(QStringLiteral("/usr/bin/paccache"), {QStringLiteral("-rk2")});
    }
    if (task == QStringLiteral("refresh_keys")) {
        return runStreamingCommand(QStringLiteral("/usr/bin/pacman-key"), {QStringLiteral("--refresh-keys")});
    }
    if (task == QStringLiteral("rank_mirrors")) {
        const QString path = QStringLiteral("/etc/pacman.d/mirrorlist");
        QTemporaryFile candidate;
        auto error = KAuth::ActionReply::HelperErrorReply();
        error.setErrorDescription(QStringLiteral("Could not validate, back up, or replace the mirror list."));
        if (!candidate.open()) return error;
        const auto result = runStreamingCommand(QStringLiteral("/usr/bin/reflector"),
            {QStringLiteral("--latest"), QStringLiteral("10"), QStringLiteral("--protocol"), QStringLiteral("https"),
             QStringLiteral("--sort"), QStringLiteral("rate"), QStringLiteral("--save"), candidate.fileName()});
        if (result.failed()) return result;
        if (!candidate.seek(0)) return error;
        const auto content = candidate.readAll();
        if (!content.contains("Server = https://") || QFileInfo(path).isSymLink()) return error;
        QSaveFile replacement(path);
        const auto backup = path + QStringLiteral(".archdeck-") + QString::number(QDateTime::currentMSecsSinceEpoch());
        if (!QFile::copy(path, backup) || !replacement.open(QIODevice::WriteOnly)
            || replacement.write(content) != content.size() || !replacement.commit()) return error;
        return KAuth::ActionReply::SuccessReply();
    }
    if (task == QStringLiteral("clean_journal")) {
        return runStreamingCommand(QStringLiteral("/usr/bin/journalctl"), {QStringLiteral("--vacuum-time=2weeks")});
    }

    auto reply = KAuth::ActionReply::HelperErrorReply();
    reply.setErrorDescription(QStringLiteral("Unknown maintenance task"));
    return reply;
}

KAuth::ActionReply AuthHelper::saveconfig(const QVariantMap &args) {
    const QString path = QStringLiteral("/etc/pacman.conf");
    const QByteArray original = args.value(QStringLiteral("original")).toByteArray();
    const QByteArray content = args.value(QStringLiteral("content")).toByteArray();
    auto error = KAuth::ActionReply::HelperErrorReply();
    error.setErrorDescription(QStringLiteral("Configuration changed on disk or could not be saved."));
    QLockFile lock(QStringLiteral("/run/archdeck-config.lock"));
    QFile current(path);
    if (original.isEmpty() || content.isEmpty() || content.size() > 1024 * 1024
        || !lock.tryLock(0) || QFileInfo(path).isSymLink() || !current.open(QIODevice::ReadOnly)
        || current.readAll() != original) return error;
    QTemporaryFile candidate;
    if (!candidate.open() || candidate.write(content) != content.size() || !candidate.flush()) return error;
    QProcess validate;
    validate.start(QStringLiteral("/usr/bin/pacman-conf"), {QStringLiteral("--config"), candidate.fileName(), QStringLiteral("--repo-list")});
    if (!validate.waitForFinished(10000) || validate.exitStatus() != QProcess::NormalExit
        || validate.exitCode() != 0 || validate.readAllStandardOutput().trimmed().isEmpty()
        || !validate.readAllStandardError().trimmed().isEmpty()) {
        error.setErrorDescription(QStringLiteral("pacman-conf rejected the configuration."));
        return error;
    }
    const QString backup = path + QStringLiteral(".archdeck-") + QString::number(QDateTime::currentMSecsSinceEpoch());
    QSaveFile replacement(path);
    if (!current.seek(0) || current.readAll() != original || !QFile::copy(path, backup)
        || !replacement.open(QIODevice::WriteOnly) || replacement.write(content) != content.size()
        || !replacement.commit()) return error;
    return KAuth::ActionReply::SuccessReply();
}

KAUTH_HELPER_MAIN("org.archdeck.auth", AuthHelper)
