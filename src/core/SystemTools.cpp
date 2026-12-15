#include "SystemTools.h"
#include <QFutureWatcher>
#include <QRegularExpression>
#include <QUrl>
#include <QFile>
#include <QtConcurrent/QtConcurrentRun>

namespace ArchDeck {
namespace {
using Commands = QMap<QString, QStringList>;
bool validUnit(const QString &unit) {
    static const QRegularExpression name(QStringLiteral("^[a-zA-Z0-9_@][a-zA-Z0-9_@.:\\\\-]*\\.(service|timer|socket|mount|target|path)$"));
    return unit.size() <= 255 && name.match(unit).hasMatch();
}
}
SystemTools::SystemTools(ShellRunner *runner, QObject *parent) : QObject(parent), m_runner(runner) {}
SystemTools::~SystemTools() { m_pool.waitForDone(); }

void SystemTools::inspect(const QString &topic, const QString &unit, bool user) {
    static const Commands commands{
        {"Services", {"systemctl", "list-unit-files", "--type=service,timer,socket", "--no-pager"}},
        {"Failed units", {"systemctl", "--failed", "--no-pager"}},
        {"Unit status", {"systemctl", "status", "--no-pager", "--full"}},
        {"Journal", {"journalctl", "-b", "-n", "150", "--no-pager"}},
        {"Disks and mounts", {"lsblk", "-o", "NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS,FSAVAIL,FSUSE%"}},
        {"Kernel", {"uname", "-a"}},
        {"Drivers", {"lspci", "-k"}},
        {"Firmware devices", {"fwupdmgr", "get-devices"}},
        {"Network", {"nmcli", "device", "status"}},
        {"Bluetooth", {"bluetoothctl", "devices"}},
        {"Pacman configuration", {"pacman-conf"}},
        {"Cached packages", {"paccache", "-d", "-k0", "-v"}},
        {"Snapshots", {"snapper", "list"}},
        {"Flatpak remotes", {"flatpak", "remotes", "--show-details"}},
        {"Flatpak permissions", {"flatpak", "permission-list"}},
        {"Snap refreshes", {"snap", "refresh", "--list"}},
        {"Package history", {"tail", "-n", "200", "/var/log/pacman.log"}}
    };
    ++m_generation;
    QStringList args = commands.value(topic);
    if (args.isEmpty()) return;
    const QString program = args.takeFirst();
    if (user && (program == QStringLiteral("systemctl") || program == QStringLiteral("journalctl")))
        args.prepend(QStringLiteral("--user"));
    if (topic == QStringLiteral("Unit status") || (topic == QStringLiteral("Journal") && !unit.isEmpty())) {
        if (!validUnit(unit)) {
            m_report = QStringLiteral("Enter the full unit name, such as NetworkManager.service.");
            emit reportChanged();
            return;
        }
        if (topic == QStringLiteral("Journal")) args << QStringLiteral("-u");
        args << unit;
    }
    m_report = QStringLiteral("Loading…");
    emit reportChanged();
    auto *watcher = new QFutureWatcher<CommandResult>(this);
    connect(watcher, &QFutureWatcher<CommandResult>::finished, this, [this, watcher, generation=m_generation]() {
        const auto result = watcher->result();
        watcher->deleteLater();
        if (generation != m_generation) return;
        m_report = QString(result.stdOut + result.stdErr).trimmed();
        if (!result.success()) m_report += QStringLiteral("\nCommand exited with status %1.").arg(result.exitCode);
        if (m_report.isEmpty()) m_report = QStringLiteral("No entries.");
        emit reportChanged();
    });
    watcher->setFuture(QtConcurrent::run(&m_pool, [program, args]() { return ShellRunner::runSync(program, args); }));
}

void SystemTools::serviceAction(const QString &action, const QString &unit, bool user) {
    const QStringList allowed{"start", "stop", "restart", "enable", "disable"};
    if (!validUnit(unit) || !allowed.contains(action)) {
        m_report = QStringLiteral("Select an action and enter a valid systemd unit name.");
        emit reportChanged();
        return;
    }
    QStringList args;
    if (user) args << QStringLiteral("--user");
    args << action << unit;
    m_runner->runInteractive(action + QLatin1Char(' ') + unit, QStringLiteral("/usr/bin/systemctl"), args,
        [this, unit, user](bool) { inspect(QStringLiteral("Unit status"), unit, user); });
}

void SystemTools::openSettings(const QString &module) {
    const QStringList allowed{"kcm_kscreen", "kcm_pulseaudio", "kcm_powerdevilprofilesconfig", "kcm_lookandfeel",
        "kcm_keys", "kcm_autostart", "kcm_kwinrules", "kcm_networkmanagement", "kcm_bluetooth"};
    if (allowed.contains(module))
        m_runner->runStreaming(QStringLiteral("Plasma settings"), QStringLiteral("kcmshell6"), {module});
}

void SystemTools::flatpakRemote(bool add, const QString &name, const QString &url, bool user) {
    static const QRegularExpression validName(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9_.-]*$"));
    const QUrl endpoint(url, QUrl::StrictMode);
    if (!validName.match(name).hasMatch() || (add && (!endpoint.isValid() || endpoint.host().isEmpty()
        || endpoint.scheme() != QStringLiteral("https") || !endpoint.userInfo().isEmpty()))) {
        m_report = QStringLiteral("Enter a remote name and an HTTPS repository URL.");
        emit reportChanged();
        return;
    }
    QStringList args{add ? QStringLiteral("remote-add") : QStringLiteral("remote-delete"),
        user ? QStringLiteral("--user") : QStringLiteral("--system"), name};
    if (add) args.append(url);
    m_runner->runInteractive(QStringLiteral("Flatpak remote %1").arg(name), QStringLiteral("flatpak"), args,
        [this](bool) { inspect(QStringLiteral("Flatpak remotes"), {}, false); });
}

QString SystemTools::loadConfig() {
    QFile file(QStringLiteral("/etc/pacman.conf"));
    m_originalConfig.clear();
    if (file.open(QIODevice::ReadOnly)) m_originalConfig = file.readAll();
    if (m_originalConfig.isEmpty()) { m_report = QStringLiteral("Cannot read /etc/pacman.conf"); emit reportChanged(); }
    return QString::fromUtf8(m_originalConfig);
}

void SystemTools::saveConfig(const QString &content) {
    m_runner->runPrivilegedKAuth(QStringLiteral("Save pacman configuration"), QStringLiteral("org.archdeck.auth.saveconfig"),
        {{QStringLiteral("original"), m_originalConfig}, {QStringLiteral("content"), content.toUtf8()}},
        [this](bool ok, const QString &error) {
            m_report = ok ? QStringLiteral("Saved /etc/pacman.conf. A timestamped backup is in /etc.") : error;
            emit reportChanged();
        });
}

void SystemTools::manage(const QString &action, const QString &target) {
    static const Commands commands{
        {"Review config merges", {"pacdiff", "--sudo"}},
        {"Open recovery manager", {"timeshift-gtk"}},
        {"Create snapshot", {"sudo", "/usr/bin/snapper", "create", "--description", "ArchDeck manual snapshot"}},
        {"Refresh snaps", {"snap", "refresh"}},
        {"View snapshot changes", {"snapper", "status"}},
        {"Open partition manager", {"partitionmanager"}},
        {"Manage Flatpak permissions", {"kcmshell6", "kcm_flatpak"}},
        {"Mark package explicit", {"sudo", "/usr/bin/pacman", "-D", "--asexplicit", "--"}},
        {"Mark package as dependency", {"sudo", "/usr/bin/pacman", "-D", "--asdeps", "--"}}
    };
    QStringList args = commands.value(action);
    if (args.isEmpty()) return;
    if (action.startsWith(QStringLiteral("Mark package"))) {
        static const QRegularExpression pkg(QStringLiteral("^[a-zA-Z0-9_+][a-zA-Z0-9@._+-]*$"));
        if (!pkg.match(target).hasMatch()) { m_report = QStringLiteral("Enter a package name."); emit reportChanged(); return; }
        args.append(target);
    }
    if (action == QStringLiteral("View snapshot changes")) {
        static const QRegularExpression range(QStringLiteral("^[0-9]+\\.\\.[0-9]+$"));
        if (!range.match(target).hasMatch()) { m_report = QStringLiteral("Enter a snapshot range such as 1..2."); emit reportChanged(); return; }
        args.append(target);
    }
    const auto program = args.takeFirst();
    m_runner->runInteractive(action, program, args);
}
}
