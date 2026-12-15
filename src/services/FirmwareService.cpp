#include "FirmwareService.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace ArchDeck {

FirmwareService::FirmwareService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

bool FirmwareService::isAvailable() const {
    return ShellRunner::commandExists(QStringLiteral("fwupdmgr"));
}

QVector<PackageItem> FirmwareService::checkUpdates(QString &status) const {
    status = QStringLiteral("Checked");
    QVector<PackageItem> updates;
    if (!isAvailable()) { status = QStringLiteral("Unavailable"); return updates; }

    const auto res = ShellRunner::runSync(QStringLiteral("fwupdmgr"), {QStringLiteral("get-updates"), QStringLiteral("--json")});
    if (res.exitCode == 2) return updates;
    if (!res.success()) { status = QStringLiteral("Check failed: %1").arg(res.stdErr.trimmed()); return updates; }

    const auto doc = QJsonDocument::fromJson(res.stdOut.toUtf8());
    if (!doc.object().value(QStringLiteral("Devices")).isArray()) {
        status = QStringLiteral("Invalid firmware response");
        return updates;
    }
    const auto devices = doc.object().value(QStringLiteral("Devices")).toArray();
    for (const auto &devVal : devices) {
        const auto dev = devVal.toObject();
        const auto releases = dev.value(QStringLiteral("Releases")).toArray();
        if (releases.isEmpty()) continue;

        const auto latest = releases.first().toObject();
        PackageItem item;
        item.id = dev.value(QStringLiteral("DeviceId")).toString();
        item.name = dev.value(QStringLiteral("Name")).toString();
        item.version = dev.value(QStringLiteral("Version")).toString();
        item.newVersion = latest.value(QStringLiteral("Version")).toString();
        item.description = latest.value(QStringLiteral("Summary")).toString();
        item.source = QStringLiteral("firmware");
        item.repository = QStringLiteral("LVFS");
        item.iconName = QStringLiteral("application-x-firmware");
        item.installed = true;
        item.hasUpdate = true;
        updates.append(std::move(item));
    }
    return updates;
}

void FirmwareService::updateFirmware(const QString &device, std::function<void(bool)> done) {
    m_runner->runInteractive(
        QStringLiteral("Firmware Update (fwupdmgr)"),
        QStringLiteral("fwupdmgr"),
        {QStringLiteral("update"), device},
        done);
}

} // namespace ArchDeck
