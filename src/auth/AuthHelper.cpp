#include "AuthHelper.h"
#include <KAuth/HelperSupport>
#include <QProcess>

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
        return runStreamingCommand(
            QStringLiteral("/usr/bin/reflector"),
            {QStringLiteral("--latest"), QStringLiteral("10"),
             QStringLiteral("--protocol"), QStringLiteral("https"),
             QStringLiteral("--sort"), QStringLiteral("rate"),
             QStringLiteral("--save"), QStringLiteral("/etc/pacman.d/mirrorlist")});
    }

    auto reply = KAuth::ActionReply::HelperErrorReply();
    reply.setErrorDescription(QStringLiteral("Unknown maintenance task"));
    return reply;
}

KAUTH_HELPER_MAIN("org.archdeck.auth", AuthHelper)
