#include "TarballService.h"
#include "DesktopLauncher.h"
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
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
void createLauncherForArchive(const QString &id, const QString &archiveName, const QString &filesDir) {
    QStringList candidates;
    QStringList appRuns;
    QSet<QString> desktopPrograms;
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
                bool entry = false;
                for (const auto &line : content.split(QLatin1Char('\n'))) {
                    if (line.startsWith(QLatin1Char('['))) entry = line.trimmed() == QStringLiteral("[Desktop Entry]");
                    if (!entry) continue;
                    if (line.startsWith(QStringLiteral("Name=")) && !line.mid(5).trimmed().isEmpty())
                        displayName = line.mid(5).trimmed();
                    if (line.startsWith(QStringLiteral("Exec="))) {
                        const auto command = QProcess::splitCommand(line.mid(5).trimmed());
                        if (!command.isEmpty() && QFileInfo(command.first()).fileName() == command.first())
                            desktopPrograms.insert(command.first());
                    }
                }
            }
        } else if (fi.isExecutable() && !fileName.contains(QStringLiteral(".so"))) {
            candidates.append(fi.absoluteFilePath());
            if (fileName == QStringLiteral("AppRun")) appRuns.append(fi.absoluteFilePath());
        } else if (fileName.endsWith(QStringLiteral(".svg"), Qt::CaseInsensitive)
                   || fileName.endsWith(QStringLiteral(".png"), Qt::CaseInsensitive)) {
            if (bestIcon == QStringLiteral("application-x-executable")
                || fileName.endsWith(QStringLiteral(".svg"), Qt::CaseInsensitive)) {
                bestIcon = fi.absoluteFilePath();
            }
        }
    }

    QStringList declared;
    for (const auto &path : candidates)
        if (desktopPrograms.contains(QFileInfo(path).fileName())) declared.append(path);
    auto choices = candidates;
    if (!declared.isEmpty()) choices = declared;
    if (!appRuns.isEmpty()) choices = appRuns;
    if (choices.size() != 1) return;
    const QString desktop = tarballLauncherPath(id);
    QDir().mkpath(QFileInfo(desktop).absolutePath());
    writeDesktopLauncher(desktop, displayName, choices.first(), bestIcon);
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
            const bool removed = QDir(QDir(rootDir()).filePath(id)).removeRecursively();
            if (removed && !QStandardPaths::findExecutable(QStringLiteral("kbuildsycoca6")).isEmpty()) {
                QProcess::startDetached(QStringLiteral("kbuildsycoca6"), {});
            }
            return removed;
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
        [this, stage, name]() {
            QSaveFile manifest(stage->filePath(QStringLiteral("archive-name")));
            const auto bytes = name.toUtf8();
            const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
            const auto dest = QDir(rootDir()).filePath(id);
            if (!manifest.open(QIODevice::WriteOnly) || manifest.write(bytes) != bytes.size()
                || !manifest.commit() || !QDir().rename(stage->path(), dest))
                return QStringLiteral("Could not commit archive installation.");

            auto normalizeArchiveKey = [](QString base) {
                static const QRegularExpression extRe(
                    QStringLiteral("\\.(tar\\.(gz|xz|zst|bz2)|tgz)$"),
                    QRegularExpression::CaseInsensitiveOption);
                base.remove(extRe);
                static const QRegularExpression suffixRe(
                    QStringLiteral("([_-](x86_64|amd64|aarch64|arm64|linux|v?[0-9]+(\\.[0-9]+)*))+$"),
                    QRegularExpression::CaseInsensitiveOption);
                base.remove(suffixRe);
                return base.toLower();
            };
            const QString appKey = normalizeArchiveKey(name);
            if (!appKey.isEmpty()) {
                for (const auto &existing : listInstalled()) {
                    if (existing.id != id && normalizeArchiveKey(existing.name) == appKey) {
                        remove(existing.id);
                    }
                }
            }

            createLauncherForArchive(id, name, dest + QStringLiteral("/files"));
            if (!QStandardPaths::findExecutable(QStringLiteral("kbuildsycoca6")).isEmpty()) {
                QProcess::startDetached(QStringLiteral("kbuildsycoca6"), {});
            }
            return QString();
        });
}
}
