#include "AppImageService.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTemporaryDir>

namespace ArchDeck {
namespace {
bool fail(QString *error, const QString &message) {
    if (error) *error = message;
    return false;
}
QString launcher(const QString &name) {
    return QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation)
        + QStringLiteral("/archdeck-appimage-%1.desktop").arg(name);
}
QString iconsDir() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
        + QStringLiteral("/icons");
}
QString findInstalledIcon(const QString &baseName) {
    for (const auto &ext : {QStringLiteral("svg"), QStringLiteral("png")}) {
        const QString p = iconsDir() + QStringLiteral("/archdeck-appimage-%1.%2").arg(baseName, ext);
        if (QFileInfo::exists(p)) return p;
    }
    return QStringLiteral("application-x-executable");
}
QString extractAppImageIcon(const QString &appImagePath, const QString &baseName) {
    QTemporaryDir temp;
    if (!temp.isValid()) return QStringLiteral("application-x-executable");

    QProcess proc;
    proc.setWorkingDirectory(temp.path());
    proc.start(appImagePath, {QStringLiteral("--appimage-extract"), QStringLiteral(".DirIcon")});
    if (!proc.waitForFinished(5000) || proc.exitCode() != 0) {
        return QStringLiteral("application-x-executable");
    }

    const QFileInfo iconInfo(temp.filePath(QStringLiteral("squashfs-root/.DirIcon")));
    if (!iconInfo.exists()) return QStringLiteral("application-x-executable");

    const QString targetPath = iconInfo.isSymLink() ? iconInfo.symLinkTarget() : iconInfo.absoluteFilePath();
    if (!QFileInfo::exists(targetPath)) return QStringLiteral("application-x-executable");

    const QString ext = targetPath.endsWith(QStringLiteral(".svg"), Qt::CaseInsensitive)
        ? QStringLiteral("svg") : QStringLiteral("png");
    QDir().mkpath(iconsDir());
    const QString destIcon = iconsDir() + QStringLiteral("/archdeck-appimage-%1.%2").arg(baseName, ext);
    QFile::remove(destIcon);
    return QFile::copy(targetPath, destIcon) ? destIcon : QStringLiteral("application-x-executable");
}
} // namespace

AppImageService::AppImageService(QObject *parent) : QObject(parent) {}

QString AppImageService::applicationsDir() const {
    return QDir::homePath() + QStringLiteral("/Applications");
}

QVector<PackageItem> AppImageService::listInstalled() const {
    QVector<PackageItem> items;
    const auto files = QDir(applicationsDir()).entryInfoList({QStringLiteral("*.AppImage")}, QDir::Files | QDir::NoSymLinks);
    for (const auto &file : files) {
        PackageItem item;
        item.id = file.fileName();
        item.name = file.completeBaseName();
        item.version = QStringLiteral("AppImage");
        item.source = QStringLiteral("appimage");
        item.repository = file.absoluteFilePath();
        item.iconName = findInstalledIcon(file.completeBaseName());
        item.installed = true;
        item.installedSizeBytes = file.size();
        items.append(item);
    }
    return items;
}

bool AppImageService::installAppImage(const QString &path, QString *error) const {
    const QFileInfo src(path);
    const QString name = src.fileName();
    const QString dest = QDir(applicationsDir()).filePath(name);
    if (!src.isFile() || !name.endsWith(QStringLiteral(".AppImage"), Qt::CaseInsensitive)
        || path.contains(QLatin1Char('\n')) || path.contains(QLatin1Char('\r')))
        return fail(error, QStringLiteral("Invalid AppImage file."));
    if (!QDir().mkpath(applicationsDir()) || QFileInfo(dest).isSymLink())
        return fail(error, QStringLiteral("Invalid installation destination."));
    if (src.canonicalFilePath() != QFileInfo(dest).canonicalFilePath()) {
        QFile input(path);
        QSaveFile output(dest);
        if (!input.open(QIODevice::ReadOnly) || !output.open(QIODevice::WriteOnly))
            return fail(error, QStringLiteral("Cannot open AppImage for copying."));
        QByteArray buffer(65536, Qt::Uninitialized);
        qint64 count;
        while ((count = input.read(buffer.data(), buffer.size())) > 0) {
            if (output.write(buffer.constData(), count) != count) return fail(error, output.errorString());
        }
        if (count < 0 || !output.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner)
            || !output.commit()) return fail(error, QStringLiteral("Could not save the AppImage."));
    } else if (!QFile::setPermissions(dest, src.permissions() | QFileDevice::ExeOwner)) {
        return fail(error, QStringLiteral("Could not set executable permission."));
    }
    const QString iconPath = extractAppImageIcon(dest, src.completeBaseName());
    const QString desktop = launcher(src.completeBaseName());
    QDir().mkpath(QFileInfo(desktop).absolutePath());
    QSaveFile file(desktop);
    QString exec = dest;
    exec.replace(QStringLiteral("\\"), QStringLiteral("\\\\\\\\"));
    for (QChar ch : QStringLiteral("\"$`")) exec.replace(QString(ch), QStringLiteral("\\\\") + ch);
    exec.replace(QStringLiteral("%"), QStringLiteral("%%"));
    QString label = src.completeBaseName();
    label.replace(QStringLiteral("\\"), QStringLiteral("\\\\"));
    const QByteArray entry = QStringLiteral("[Desktop Entry]\nType=Application\nName=%1\nExec=\"%2\"\nIcon=%3\nCategories=Utility;\n")
        .arg(label, exec, iconPath).toUtf8();
    if (!file.open(QIODevice::WriteOnly) || file.write(entry) != entry.size() || !file.commit())
        return fail(error, QStringLiteral("AppImage installed, but its launcher could not be saved."));
    return true;
}

bool AppImageService::removeAppImage(const QString &name, QString *error) const {
    if (QFileInfo(name).fileName() != name || !name.endsWith(QStringLiteral(".AppImage"), Qt::CaseInsensitive))
        return fail(error, QStringLiteral("Invalid AppImage name."));
    const QFileInfo file(QDir(applicationsDir()).filePath(name));
    if (file.isSymLink() || !file.isFile() || !QFile::remove(file.absoluteFilePath()))
        return fail(error, QStringLiteral("Could not remove AppImage."));
    for (const auto &ext : {QStringLiteral("svg"), QStringLiteral("png")}) {
        QFile::remove(iconsDir() + QStringLiteral("/archdeck-appimage-%1.%2").arg(file.completeBaseName(), ext));
    }
    const QString desktop = launcher(file.completeBaseName());
    if (QFileInfo::exists(desktop) && !QFile::remove(desktop))
        return fail(error, QStringLiteral("AppImage removed, but its launcher could not be removed."));
    return true;
}
}
