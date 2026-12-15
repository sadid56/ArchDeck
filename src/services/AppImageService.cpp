#include "AppImageService.h"
#include "DesktopLauncher.h"
#include <QtEndian>
#include <QImageReader>
#include <unistd.h>
#include <sys/resource.h>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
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
    const QString fallback = QStringLiteral("application-x-executable");
    QFile image(appImagePath);
    if (!image.open(QIODevice::ReadOnly)) return fallback;
    // Type 2 images contain a SquashFS v4 superblock after their ELF runtime.
    const auto prefix = image.read(8 * 1024 * 1024);
    if (!prefix.startsWith("\x7f" "ELF") || prefix.mid(8, 3) != QByteArray("AI\x02", 3)) return fallback;
    qsizetype offset = -1;
    while ((offset = prefix.indexOf("hsqs", offset + 1)) >= 0) {
        if (offset + 96 <= prefix.size() && qFromLittleEndian<quint16>(prefix.constData() + offset + 28) == 4
            && qFromLittleEndian<quint16>(prefix.constData() + offset + 30) == 0) break;
    }
    if (offset < 0) return fallback;

    QTemporaryDir temp;
    if (!temp.isValid()) return fallback;
    const QString extracted = temp.filePath(QStringLiteral("icon"));
    QProcess reader;
    reader.setStandardOutputFile(extracted);
    reader.setStandardErrorFile(QProcess::nullDevice());
    reader.setChildProcessModifier([]() {
        const rlimit limit{2 * 1024 * 1024, 2 * 1024 * 1024};
        if (setrlimit(RLIMIT_FSIZE, &limit) != 0) _exit(1);
    });
    reader.start(QStringLiteral("/usr/bin/sqfscat"), {QStringLiteral("-p"), QStringLiteral("1"),
        QStringLiteral("-mem"), QStringLiteral("16M"), QStringLiteral("-o"), QString::number(offset),
        appImagePath, QStringLiteral(".DirIcon")});
    if (!reader.waitForFinished(5000) || reader.exitStatus() != QProcess::NormalExit || reader.exitCode() != 0)
        return fallback;

    QFile data(extracted);
    if (!data.open(QIODevice::ReadOnly)) return fallback;
    QImageReader decoder(&data);
    const auto format = decoder.format();
    if (format != "png" && format != "svg") return fallback;
    const QSize size = decoder.size();
    if (!size.isValid() || size.isEmpty() || size.width() > 4096 || size.height() > 4096) return fallback;
    decoder.setScaledSize(size.scaled(256, 256, Qt::KeepAspectRatio));
    const QImage icon = decoder.read();
    if (icon.isNull() || !QDir().mkpath(iconsDir())) return fallback;
    const QString dest = iconsDir() + QStringLiteral("/archdeck-appimage-%1.png").arg(baseName);
    QSaveFile output(dest);
    if (!output.open(QIODevice::WriteOnly) || !icon.save(&output, "PNG") || !output.commit()) return fallback;
    return dest;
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

    auto normalizeAppKey = [](QString base) {
        static const QRegularExpression suffixRe(
            QStringLiteral("([_-](x86_64|amd64|aarch64|arm64|linux|appimage|v?[0-9]+(\\.[0-9]+)*))+$"),
            QRegularExpression::CaseInsensitiveOption);
        base.remove(suffixRe);
        return base.toLower();
    };
    const QString appKey = normalizeAppKey(src.completeBaseName());
    if (!appKey.isEmpty()) {
        const QDir appDir(applicationsDir());
        for (const QFileInfo &existing : appDir.entryInfoList({QStringLiteral("*.AppImage"), QStringLiteral("*.appimage")}, QDir::Files)) {
            if (existing.fileName() != name && normalizeAppKey(existing.completeBaseName()) == appKey) {
                QFile::remove(existing.absoluteFilePath());
                QFile::remove(launcher(existing.completeBaseName()));
            }
        }
        const QDir desktopDir(QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation));
        for (const QFileInfo &dEntry : desktopDir.entryInfoList({QStringLiteral("*.desktop")}, QDir::Files)) {
            if (dEntry.absoluteFilePath() == desktop) continue;
            QFile f(dEntry.absoluteFilePath());
            if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
                const QString content = QString::fromUtf8(f.readAll());
                const bool pointsToAppDir = content.contains(applicationsDir(), Qt::CaseInsensitive);
                if (pointsToAppDir && normalizeAppKey(dEntry.completeBaseName()).contains(appKey)) {
                    QFile::remove(dEntry.absoluteFilePath());
                }
            }
        }
    }

    if (!writeDesktopLauncher(desktop, src.completeBaseName(), dest, iconPath))
        return fail(error, QStringLiteral("AppImage installed, but its launcher could not be saved."));
    for (const auto &ext : {QStringLiteral("png"), QStringLiteral("svg")}) {
        const auto cached = iconsDir() + QStringLiteral("/archdeck-appimage-%1.%2").arg(src.completeBaseName(), ext);
        if (cached != iconPath) QFile::remove(cached);
    }
    if (!QStandardPaths::findExecutable(QStringLiteral("kbuildsycoca6")).isEmpty()) {
        QProcess::startDetached(QStringLiteral("kbuildsycoca6"), {});
    }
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

    const QDir desktopDir(QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation));
    const QString absAppPath = file.absoluteFilePath();
    const QString lowerBase = file.completeBaseName().toLower();
    for (const QFileInfo &dEntry : desktopDir.entryInfoList({QStringLiteral("*.desktop")}, QDir::Files)) {
        QFile f(dEntry.absoluteFilePath());
        if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
            const QString content = QString::fromUtf8(f.readAll());
            if (content.contains(absAppPath, Qt::CaseInsensitive) ||
                (content.contains(applicationsDir(), Qt::CaseInsensitive) &&
                 dEntry.completeBaseName().toLower().contains(lowerBase.section(QLatin1Char('-'), 0, 0)))) {
                QFile::remove(dEntry.absoluteFilePath());
            }
        }
    }

    if (!QStandardPaths::findExecutable(QStringLiteral("kbuildsycoca6")).isEmpty()) {
        QProcess::startDetached(QStringLiteral("kbuildsycoca6"), {});
    }
    return true;
}
}
