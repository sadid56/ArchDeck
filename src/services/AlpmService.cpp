#include "AlpmService.h"
#include <alpm.h>
#include <alpm_list.h>
#include <QDir>
#include <algorithm>
#include <cstring>
#include <QFileInfo>

namespace ArchDeck {

namespace {

alpm_handle_t *openAlpmHandle() {
    const auto dbPath = ShellRunner::runSync(QStringLiteral("pacman-conf"), {QStringLiteral("DBPath")});
    const auto root = ShellRunner::runSync(QStringLiteral("pacman-conf"), {QStringLiteral("RootDir")});
    const auto repos = ShellRunner::runSync(QStringLiteral("pacman-conf"), {QStringLiteral("--repo-list")});
    if (!dbPath.success() || !root.success() || !repos.success()) return nullptr;
    alpm_errno_t err = ALPM_ERR_OK;
    auto *handle = alpm_initialize(root.stdOut.trimmed().toUtf8().constData(),
                                   dbPath.stdOut.trimmed().toUtf8().constData(), &err);
    if (!handle) return nullptr;
    for (const auto &repo : repos.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts))
        alpm_register_syncdb(handle, repo.trimmed().toUtf8().constData(), ALPM_SIG_USE_DEFAULT);
    return handle;
}

PackageItem packageFromAlpm(alpm_pkg_t *pkg, const QString &repo, bool isInstalled) {
    PackageItem item;
    item.id = QString::fromUtf8(alpm_pkg_get_name(pkg));
    item.name = item.id;
    item.iconName = item.id;
    item.version = QString::fromUtf8(alpm_pkg_get_version(pkg));
    item.description = QString::fromUtf8(alpm_pkg_get_desc(pkg) ? alpm_pkg_get_desc(pkg) : "");
    item.url = QString::fromUtf8(alpm_pkg_get_url(pkg) ? alpm_pkg_get_url(pkg) : "");
    item.source = QStringLiteral("pacman");
    item.repository = repo;
    item.installed = isInstalled;
    item.installedSizeBytes = static_cast<qint64>(alpm_pkg_get_isize(pkg));
    item.isExplicit = (alpm_pkg_get_reason(pkg) == ALPM_PKG_REASON_EXPLICIT);

    for (alpm_list_t *d = alpm_pkg_get_depends(pkg); d; d = alpm_list_next(d)) {
        auto *dep = static_cast<alpm_depend_t *>(d->data);
        if (dep && dep->name) {
            item.dependsOn.append(QString::fromUtf8(dep->name));
        }
    }
    return item;
}

} // namespace

AlpmService::AlpmService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

QVector<PackageItem> AlpmService::listInstalled() const {
    QVector<PackageItem> result;
    alpm_handle_t *handle = openAlpmHandle();
    if (!handle) return result;

    alpm_db_t *localDb = alpm_get_localdb(handle);
    for (alpm_list_t *i = alpm_db_get_pkgcache(localDb); i; i = alpm_list_next(i)) {
        auto *pkg = static_cast<alpm_pkg_t *>(i->data);
        if (!pkg) continue;
        PackageItem item = packageFromAlpm(pkg, QStringLiteral("local"), true);
        item.source = QStringLiteral("foreign");
        for (auto *db = alpm_get_syncdbs(handle); db; db = db->next) {
            auto *repo = static_cast<alpm_db_t *>(db->data);
            if (alpm_db_get_pkg(repo, alpm_pkg_get_name(pkg))) {
                item.repository = QString::fromUtf8(alpm_db_get_name(repo));
                item.source = QStringLiteral("pacman");
                break;
            }
        }
        result.append(item);
    }

    alpm_release(handle);
    return result;
}

QVector<PackageItem> AlpmService::listSync() const {
    QVector<PackageItem> result;
    alpm_handle_t *handle = openAlpmHandle();
    if (!handle) return result;

    alpm_db_t *localDb = alpm_get_localdb(handle);
    for (alpm_list_t *dbs = alpm_get_syncdbs(handle); dbs; dbs = alpm_list_next(dbs)) {
        auto *db = static_cast<alpm_db_t *>(dbs->data);
        const QString repoName = QString::fromUtf8(alpm_db_get_name(db));
        for (alpm_list_t *i = alpm_db_get_pkgcache(db); i; i = alpm_list_next(i)) {
            auto *pkg = static_cast<alpm_pkg_t *>(i->data);
            if (!pkg) continue;
            const char *pkgName = alpm_pkg_get_name(pkg);
            const bool isInstalled = (alpm_db_get_pkg(localDb, pkgName) != nullptr);
            result.append(packageFromAlpm(pkg, repoName, isInstalled));
        }
    }

    alpm_release(handle);
    return result;
}

QVector<PackageItem> AlpmService::searchSync(const QString &query) const {
    QVector<PackageItem> result;
    if (query.trimmed().isEmpty()) return result;

    alpm_handle_t *handle = openAlpmHandle();
    if (!handle) return result;

    alpm_db_t *localDb = alpm_get_localdb(handle);
    alpm_list_t *needles = nullptr;
    needles = alpm_list_add(needles, strdup(query.toUtf8().constData()));

    for (alpm_list_t *dbs = alpm_get_syncdbs(handle); dbs; dbs = alpm_list_next(dbs)) {
        auto *db = static_cast<alpm_db_t *>(dbs->data);
        const QString repoName = QString::fromUtf8(alpm_db_get_name(db));
        alpm_list_t *matches = nullptr;
        if (alpm_db_search(db, needles, &matches) == 0) {
            for (alpm_list_t *m = matches; m; m = alpm_list_next(m)) {
                auto *pkg = static_cast<alpm_pkg_t *>(m->data);
                if (!pkg) continue;
                const char *pkgName = alpm_pkg_get_name(pkg);
                const bool isInstalled = (alpm_db_get_pkg(localDb, pkgName) != nullptr);
                result.append(packageFromAlpm(pkg, repoName, isInstalled));
            }
            alpm_list_free(matches);
        }
        if (result.size() >= 150) break;
    }

    alpm_list_free_inner(needles, free);
    alpm_list_free(needles);
    alpm_release(handle);
    return result;
}

QVector<PackageItem> AlpmService::checkUpdates(QString &status) const {
    status = QStringLiteral("Checked");
    QVector<PackageItem> updates;
    const auto res = ShellRunner::runSync(QStringLiteral("checkupdates"), {}, 120000);
    if (res.exitCode == 2) return updates;
    if (!res.success()) {
        status = QStringLiteral("Check failed: %1").arg(res.stdErr.trimmed());
        return updates;
    }
    for (const auto &line : res.stdOut.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
        const auto parts = line.simplified().split(QLatin1Char(' '));
        if (parts.size() != 4 || parts[2] != QStringLiteral("->")) {
            status = QStringLiteral("Unexpected checkupdates output");
            continue;
        }
        PackageItem item;
        item.id = item.name = parts[0];
        item.version = parts[1];
        item.newVersion = parts[3];
        item.source = QStringLiteral("pacman");
        item.hasUpdate = item.installed = true;
        updates.append(item);
    }
    return updates;
}

QStringList AlpmService::requiredBy(const QString &pkgName) const {
    QStringList list;
    alpm_handle_t *handle = openAlpmHandle();
    if (!handle) return list;

    alpm_db_t *localDb = alpm_get_localdb(handle);
    alpm_pkg_t *pkg = alpm_db_get_pkg(localDb, pkgName.toUtf8().constData());
    if (pkg) {
        alpm_list_t *req = alpm_pkg_compute_requiredby(pkg);
        for (alpm_list_t *r = req; r; r = alpm_list_next(r)) {
            list.append(QString::fromUtf8(static_cast<const char *>(r->data)));
            free(r->data);
        }
        alpm_list_free(req);
    }
    alpm_release(handle);
    return list;
}

QStringList AlpmService::dependsOn(const QString &pkgName) const {
    QStringList list;
    alpm_handle_t *handle = openAlpmHandle();
    if (!handle) return list;

    alpm_db_t *localDb = alpm_get_localdb(handle);
    alpm_pkg_t *pkg = alpm_db_get_pkg(localDb, pkgName.toUtf8().constData());
    if (!pkg) {
        for (alpm_list_t *dbs = alpm_get_syncdbs(handle); dbs && !pkg; dbs = alpm_list_next(dbs)) {
            pkg = alpm_db_get_pkg(static_cast<alpm_db_t *>(dbs->data), pkgName.toUtf8().constData());
        }
    }
    if (pkg) {
        for (alpm_list_t *d = alpm_pkg_get_depends(pkg); d; d = alpm_list_next(d)) {
            auto *dep = static_cast<alpm_depend_t *>(d->data);
            if (dep && dep->name) {
                list.append(QString::fromUtf8(dep->name));
            }
        }
    }
    alpm_release(handle);
    return list;
}

QStringList AlpmService::installedFiles(const QString &pkgName) const {
    QStringList files;
    alpm_handle_t *handle = openAlpmHandle();
    if (!handle) return files;

    alpm_db_t *localDb = alpm_get_localdb(handle);
    alpm_pkg_t *pkg = alpm_db_get_pkg(localDb, pkgName.toUtf8().constData());
    if (pkg) {
        alpm_filelist_t *filelist = alpm_pkg_get_files(pkg);
        if (filelist) {
            const size_t limit = std::min<size_t>(filelist->count, 200);
            for (size_t i = 0; i < limit; ++i) {
                files.append(QLatin1Char('/') + QString::fromUtf8(filelist->files[i].name));
            }
        }
    }
    alpm_release(handle);
    return files;
}

void AlpmService::installPackages(const QStringList &packages, std::function<void(bool)> done) {
    QStringList args{QStringLiteral("/usr/bin/pacman"), QStringLiteral("-S"), QStringLiteral("--")};
    args.append(packages);
    m_runner->runInteractive(QStringLiteral("Install packages"), QStringLiteral("/usr/bin/sudo"), args, done);
}

void AlpmService::installLocalPackage(const QString &path, std::function<void(bool)> done) {
    m_runner->runInteractive(QStringLiteral("Install local package"), QStringLiteral("/usr/bin/sudo"),
        {QStringLiteral("/usr/bin/pacman"), QStringLiteral("-U"), QStringLiteral("--"), QFileInfo(path).absoluteFilePath()}, done);
}

void AlpmService::removePackages(const QStringList &packages, std::function<void(bool)> done) {
    QStringList args{QStringLiteral("/usr/bin/pacman"), QStringLiteral("-Rs"), QStringLiteral("--")};
    args.append(packages);
    m_runner->runInteractive(QStringLiteral("Review package removal"), QStringLiteral("/usr/bin/sudo"), args, done);
}

void AlpmService::upgradeSystem(std::function<void(bool)> done) {
    m_runner->runInteractive(QStringLiteral("Arch system upgrade"), QStringLiteral("/usr/bin/sudo"),
        {QStringLiteral("/usr/bin/pacman"), QStringLiteral("-Syu")}, done);
}
}
