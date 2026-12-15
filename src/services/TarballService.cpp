#include "TarballService.h"
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUuid>
#include <memory>

namespace ArchDeck {
namespace {
QString rootDir() { return QDir::homePath() + QStringLiteral("/.local/opt/archdeck"); }
QString tarballLauncherPath(const QString &id) {
    return QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation)
        + QStringLiteral("/archdeck-tarball-%1.desktop").arg(id);
}
QString escapeDesktopExec(QString value) {
    value.replace(QStringLiteral("\\"), QStringLiteral("\\\\\\\\"));
    for (QChar ch : QStringLiteral("\"$`")) value.replace(QString(ch), QStringLiteral("\\\\") + ch);
    value.replace(QStringLiteral("%"), QStringLiteral("%%"));
    return value;
}
void createLauncherForArchive(const QString &id, const QString &archiveName, const QString &filesDir) {
    QString bestExec;
    QString bestIcon = QStringLiteral("application-x-executable");
    QString displayName = QFileInfo(archiveName).completeBaseName();

    QDirIterator it(filesDir, QDir::Files | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        const QFileInfo fi = it.fileInfo();
        const QString fileName = fi.fileName();
        if (fileName.endsWith(QStringLiteral(".desktop"), Qt::CaseInsensitive)) {
            QFile df(fi.absoluteFilePath());
            if (df.open(QIODevice::ReadOnly | QIODevice::Text)) {
                const QString content = QString::fromUtf8(df.read(8192));
                for (const auto &line : content.split(QLatin1Char('\n'))) {
                    if (line.startsWith(QStringLiteral("Name="))) {
                        const QString n = line.mid(5).trimmed();
                        if (!n.isEmpty()) displayName = n;
                        break;
                    }
                }
            }
        } else if (fi.isExecutable() && !fileName.contains(QStringLiteral(".so"))) {
            if (bestExec.isEmpty() || fi.absoluteFilePath().contains(QStringLiteral("/bin/"))) {
                bestExec = fi.absoluteFilePath();
            }
        } else if (fileName.endsWith(QStringLiteral(".svg"), Qt::CaseInsensitive)
                   || fileName.endsWith(QStringLiteral(".png"), Qt::CaseInsensitive)) {
            if (bestIcon == QStringLiteral("application-x-executable")
                || fileName.endsWith(QStringLiteral(".svg"), Qt::CaseInsensitive)) {
                bestIcon = fi.absoluteFilePath();
            }
        }
    }

    if (bestExec.isEmpty()) return;

    const QString desktop = tarballLauncherPath(id);
    QDir().mkpath(QFileInfo(desktop).absolutePath());
    QSaveFile file(desktop);
    displayName.replace(QStringLiteral("\\"), QStringLiteral("\\\\"));
    const QByteArray entry = QStringLiteral("[Desktop Entry]\nType=Application\nName=%1\nExec=\"%2\"\nIcon=%3\nCategories=Utility;\n")
        .arg(displayName, escapeDesktopExec(bestExec), bestIcon).toUtf8();
    if (file.open(QIODevice::WriteOnly) && file.write(entry) == entry.size()) {
        file.commit();
    }
}
} // namespace

TarballService::TarballService(ShellRunner *runner, QObject *parent) : QObject(parent), m_runner(runner) {}

QVector<PackageItem> TarballService::listInstalled() const {
    QVector<PackageItem> items;
    for (const auto &dir : QDir(rootDir()).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks)) {
        if (QUuid(dir.fileName()).isNull()) continue;
        QFile manifest(dir.filePath() + QStringLiteral("/archive-name"));
        if (!manifest.open(QIODevice::ReadOnly)) continue;
        PackageItem item;
        item.name = QString::fromUtf8(manifest.read(1024));
        item.id = dir.fileName();
        item.repository = dir.filePath() + QStringLiteral("/files");
        item.source = QStringLiteral("tarball");
        item.installed = true;
        items.append(item);
    }
    return items;
}

bool TarballService::remove(const QString &id) const {
    for (const auto &item : listInstalled()) {
        if (item.id == id) {
            QFile::remove(tarballLauncherPath(id));
            return QDir(QDir(rootDir()).filePath(id)).removeRecursively();
        }
    }
    return false;
}

void TarballService::installTarball(const QString &path, std::function<void(bool)> done) {
    const QString label = QStringLiteral("Install archive");
    QDir().mkpath(rootDir());
    auto stage = std::make_shared<QTemporaryDir>(rootDir() + QStringLiteral("/.stage-XXXXXX"));
    const QString files = stage->filePath(QStringLiteral("files"));
    if (!QFileInfo(path).isFile() || !stage->isValid() || !QDir().mkpath(files)) {
        emit m_runner->taskFinished(label, false, QStringLiteral("Cannot stage archive."));
        if (done) done(false);
        return;
    }
    const QString name = QFileInfo(path).fileName();
    m_runner->runStreaming(label, QStringLiteral("bsdtar"),
        {QStringLiteral("--no-same-owner"), QStringLiteral("--no-same-permissions"),
         QStringLiteral("-xf"), QFileInfo(path).absoluteFilePath(), QStringLiteral("-C"), files},
        [done](bool ok, int) { if (done) done(ok); },
        [stage, name]() {
            QSaveFile manifest(stage->filePath(QStringLiteral("archive-name")));
            const auto bytes = name.toUtf8();
            const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
            const auto dest = QDir(rootDir()).filePath(id);
            if (!manifest.open(QIODevice::WriteOnly) || manifest.write(bytes) != bytes.size()
                || !manifest.commit() || !QDir().rename(stage->path(), dest))
                return QStringLiteral("Could not commit archive installation.");
            createLauncherForArchive(id, name, dest + QStringLiteral("/files"));
            return QString();
        });
}
}
