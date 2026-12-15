#include "TarballService.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QTemporaryDir>
#include <QUuid>
#include <memory>

namespace ArchDeck {
namespace {
QString rootDir() { return QDir::homePath() + QStringLiteral("/.local/opt/archdeck"); }
}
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
    for (const auto &item : listInstalled())
        if (item.id == id) return QDir(QDir(rootDir()).filePath(id)).removeRecursively();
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
        [this, stage, name, done, label](bool ok, int) {
            if (ok) {
                QSaveFile manifest(stage->filePath(QStringLiteral("archive-name")));
                const auto bytes = name.toUtf8();
                const auto dest = QDir(rootDir()).filePath(QUuid::createUuid().toString(QUuid::WithoutBraces));
                ok = manifest.open(QIODevice::WriteOnly) && manifest.write(bytes) == bytes.size()
                    && manifest.commit() && QDir().rename(stage->path(), dest);
                if (!ok) emit m_runner->taskFinished(label, false, QStringLiteral("Could not commit archive installation."));
            }
            if (done) done(ok);
        });
}
}
