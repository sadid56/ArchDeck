#include "AppController.h"
#include <QCoreApplication>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QUrl>
#include <QVersionNumber>
#include <QXmlStreamReader>
#include <QtConcurrent/QtConcurrentRun>

namespace ArchDeck {

AppController::AppController(QObject *parent)
    : QObject(parent)
    , m_alpm(&m_shellRunner, this)
    , m_aur(&m_shellRunner, &m_settings, this)
    , m_flatpak(&m_shellRunner, this)
    , m_appImage(this)
    , m_tarball(&m_shellRunner, this)
    , m_firmware(&m_shellRunner, this)
    , m_kdeWidgets(&m_shellRunner, this)
    , m_maintenance(&m_shellRunner, this)
    , m_security(this) {

    connect(&m_shellRunner, &ShellRunner::taskStarted, this, [this]() { m_taskOutput.clear(); });
    connect(&m_shellRunner, &ShellRunner::outputLine, this, [this](const QString &line, bool) {
        m_taskOutput += line + QLatin1Char('\n');
        if (m_taskOutput.size() > 4096) m_taskOutput = m_taskOutput.right(4096);
    });
    connect(&m_shellRunner, &ShellRunner::taskFinished, this, [this](const QString &label, bool ok, const QString &msg) {
        m_errorLogModel.addLog(label, msg + QLatin1Char('\n') + m_taskOutput.trimmed());
        emit toastRequested(ok ? QStringLiteral("%1 completed").arg(label) : QStringLiteral("%1 failed: %2").arg(label, msg), !ok);
    });
}

AppController::~AppController() { m_pool.waitForDone(); }

void AppController::setBusy(bool busy) {
    m_pending += busy ? 1 : -1;
    busy = m_pending > 0;
    if (m_busy == busy) return;
    m_busy = busy;
    emit busyChanged();
}

void AppController::refreshInstalled() {
    setBusy(true);
    auto *watcher = new QFutureWatcher<QVector<PackageItem>>(this);
    connect(watcher, &QFutureWatcher<QVector<PackageItem>>::finished, this, [this, watcher, generation=++m_installedGeneration]() {
        if (generation == m_installedGeneration) m_installedModel.setPackages(watcher->result());
        watcher->deleteLater();
        setBusy(false);
    });
    watcher->setFuture(QtConcurrent::run(&m_pool, [this]() {
        QVector<PackageItem> all = m_alpm.listInstalled();
        if (m_settings.identifyAur()) m_aur.identifyForeignPackages(all);
        if (m_settings.enableFlatpak()) {
            all.append(m_flatpak.listInstalled());
        }
        all.append(m_appImage.listInstalled());
        all.append(m_tarball.listInstalled());
        return all;
    }));
}

void AppController::searchPackages(const QString &query) {
    const auto generation = ++m_searchGeneration;
    const QString trimmed = query.trimmed();
    setBusy(true);
    auto *watcher = new QFutureWatcher<QVector<PackageItem>>(this);
    connect(watcher, &QFutureWatcher<QVector<PackageItem>>::finished, this, [this, watcher, generation]() {
        if (generation == m_searchGeneration) m_exploreModel.setPackages(watcher->result());
        watcher->deleteLater();
        setBusy(false);
    });
    watcher->setFuture(QtConcurrent::run(&m_pool, [this, trimmed]() {
        if (trimmed.isEmpty()) {
            QVector<PackageItem> results = m_alpm.listSync();
            if (m_settings.enableFlatpak()) {
                results.append(m_flatpak.listAvailable());
            }
            QVector<PackageItem> foreign;
            for (const auto &pkg : m_alpm.listInstalled()) {
                if (pkg.source == QStringLiteral("foreign")) {
                    foreign.append(pkg);
                }
            }
            if (!m_aur.activeHelper().isEmpty() && !foreign.isEmpty()) {
                m_aur.identifyForeignPackages(foreign);
            }
            results.append(foreign);
            return results;
        }
        QVector<PackageItem> results = m_alpm.searchSync(trimmed);
        results.append(m_aur.searchAur(trimmed));
        if (m_settings.enableFlatpak()) {
            results.append(m_flatpak.search(trimmed));
        }
        return results;
    }));
}

void AppController::checkUpdates() {
    if (m_checking) return;
    m_checking = true;
    setBusy(true);
    using Result = QPair<QVector<PackageItem>, QStringList>;
    auto *watcher = new QFutureWatcher<Result>(this);
    connect(watcher, &QFutureWatcher<Result>::finished, this, [this, watcher]() {
        const auto result = watcher->result();
        m_updatesModel.setPackages(result.first);
        m_updateStatus = result.second;
        emit updateStatusChanged();
        watcher->deleteLater();
        m_checking = false;
        setBusy(false);
    });
    const bool flatpak = m_settings.enableFlatpak();
    watcher->setFuture(QtConcurrent::run(&m_pool, [this, flatpak]() {
        Result result;
        auto check = [&result](const QString &label, const auto &service) {
            QString status;
            result.first.append(service.checkUpdates(status));
            result.second.append(label + QStringLiteral(": ") + status);
        };
        check(QStringLiteral("Pacman"), m_alpm);
        check(QStringLiteral("AUR"), m_aur);
        if (flatpak) check(QStringLiteral("Flatpak"), m_flatpak);
        check(QStringLiteral("Firmware"), m_firmware);
        return result;
    }));
}

void AppController::refreshWidgets() {
    searchWidgets(m_widgetQuery, false);
}

void AppController::searchWidgets(const QString &query, bool loadMore) {
    if (loadMore) {
        if (m_widgetsLoadingMore || !m_widgetsHasMore) return;
        m_widgetsLoadingMore = true;
        emit widgetsPaginationChanged();
        const int nextPage = m_widgetPage + 1;
        const int gen = m_widgetSearchGeneration;
        m_kdeWidgets.fetchStoreWidgets(m_network, m_widgetQuery, nextPage, 20,
                                       [this, gen, nextPage](QVector<PackageItem> items, bool hasMore, const QString &err) {
            m_widgetsLoadingMore = false;
            if (gen != m_widgetSearchGeneration) {
                emit widgetsPaginationChanged();
                return;
            }
            if (!err.isEmpty()) {
                m_widgetsHasMore = false;
                emit widgetsPaginationChanged();
                emit toastRequested(QStringLiteral("KDE Store: ") + err, true);
                return;
            }
            m_widgetPage = nextPage;
            m_widgetsHasMore = hasMore;
            m_widgetsModel.appendPackages(items);
            emit widgetsPaginationChanged();
        });
        return;
    }

    const int gen = ++m_widgetSearchGeneration;
    m_widgetQuery = query.trimmed();
    m_widgetPage = 0;
    m_widgetsHasMore = false;
    m_widgetsLoadingMore = true;
    emit widgetsPaginationChanged();

    QVector<PackageItem> initial;
    for (const auto &pkg : m_kdeWidgets.listInstalledWidgets()) {
        if (m_widgetQuery.isEmpty() ||
            pkg.name.contains(m_widgetQuery, Qt::CaseInsensitive) ||
            pkg.description.contains(m_widgetQuery, Qt::CaseInsensitive) ||
            pkg.id.contains(m_widgetQuery, Qt::CaseInsensitive)) {
            initial.append(pkg);
        }
    }
    m_widgetsModel.setPackages(initial);

    m_kdeWidgets.fetchStoreWidgets(m_network, m_widgetQuery, 0, 20,
                                   [this, gen](QVector<PackageItem> items, bool hasMore, const QString &err) {
        m_widgetsLoadingMore = false;
        if (gen != m_widgetSearchGeneration) {
            emit widgetsPaginationChanged();
            return;
        }
        if (!err.isEmpty()) {
            m_widgetsHasMore = false;
            emit widgetsPaginationChanged();
            emit toastRequested(QStringLiteral("KDE Store: ") + err, true);
            return;
        }
        m_widgetsHasMore = hasMore;
        m_widgetsModel.appendPackages(items);
        emit widgetsPaginationChanged();
    });
}

void AppController::installStoreWidget(const QString &downloadUrl, const QString &name) {
    m_kdeWidgets.installStoreWidget(m_network, downloadUrl, name, [this](bool ok) {
        if (ok) refreshWidgets();
    });
}

void AppController::refreshHealth() {
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher]() {
        m_healthSummary = watcher->result();
        emit healthSummaryChanged();
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run(&m_pool, [this]() {
        return m_maintenance.fetchSystemHealth();
    }));
}

void AppController::refreshSecurity() {
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher]() {
        m_securityAudit = watcher->result();
        emit securityAuditChanged();
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run(&m_pool, [this]() {
        return m_security.runSecurityAudit();
    }));
}

void AppController::installPackage(const QString &id, const QString &source, const QString &repository, const QString &scope) {
    auto onDone = [this](bool ok) {
        if (ok) refreshInstalled();
    };
    if (source == QStringLiteral("pacman")) {
        m_alpm.installPackages({repository + QLatin1Char('/') + id}, onDone);
    } else if (source == QStringLiteral("aur")) {
        m_aur.installPackage(id, onDone);
    } else if (source == QStringLiteral("flatpak")) {
        m_flatpak.transaction(QStringLiteral("install"), id, scope, repository, onDone);
    }
}

void AppController::removePackage(const QString &id, const QString &source, const QString &scope) {
    auto onDone = [this](bool ok) {
        if (ok) refreshInstalled();
    };
    if (source == QStringLiteral("pacman") || source == QStringLiteral("foreign")) {
        m_alpm.removePackages({id}, onDone);
    } else if (source == QStringLiteral("aur")) {
        m_aur.removePackage(id, onDone);
    } else if (source == QStringLiteral("flatpak")) {
        m_flatpak.transaction(QStringLiteral("uninstall"), id, scope, {}, onDone);
    } else if (source == QStringLiteral("tarball")) {
        const bool ok = m_tarball.remove(id);
        emit m_shellRunner.taskFinished(QStringLiteral("Remove managed archive"), ok, ok ? QStringLiteral("Completed") : QStringLiteral("Removal failed"));
        refreshInstalled();
    } else if (source == QStringLiteral("appimage")) {
        QString err;
        const bool ok = m_appImage.removeAppImage(id, &err);
        if (!ok) m_errorLogModel.addLog(QStringLiteral("AppImage"), err);
        emit toastRequested(ok ? QStringLiteral("Removed AppImage %1").arg(id) : err, !ok);
        if (ok) refreshInstalled();
    }
}

QStringList AppController::getRequiredBy(const QString &pkgName, const QString &source) const {
    if (source == QStringLiteral("pacman") || source == QStringLiteral("aur") || source == QStringLiteral("foreign")) {
        return m_alpm.requiredBy(pkgName);
    }
    return {};
}

void AppController::updateSource(const QString &source, const QString &target, const QString &scope) {
    auto done = [this](bool) { checkUpdates(); refreshInstalled(); };
    if (source == QStringLiteral("pacman")) m_alpm.upgradeSystem(done);
    else if (source == QStringLiteral("aur")) m_aur.upgradeAll(done);
    else if (source == QStringLiteral("flatpak")) {
        m_flatpak.transaction(QStringLiteral("update"), target, scope, {}, done);
    } else if (source == QStringLiteral("firmware") && !target.isEmpty() && !target.startsWith(QLatin1Char('-'))) {
        m_firmware.updateFirmware(target, done);
    }
}

void AppController::installLocalFile(const QString &fileUrlOrPath) {
    if (m_shellRunner.isRunning()) {
        emit toastRequested(QStringLiteral("Wait for the current transaction to finish."), true);
        return;
    }
    const QUrl url(fileUrlOrPath);
    const QString localPath = url.isLocalFile() ? url.toLocalFile() : fileUrlOrPath;
    if ((!url.scheme().isEmpty() && !url.isLocalFile()) || !QFileInfo(localPath).isFile()) {
        emit toastRequested(QStringLiteral("Choose an existing local file."), true);
        return;
    }
    const QString lower = localPath.toLower();

    if (lower.endsWith(QStringLiteral(".pkg.tar.zst")) ||
        lower.endsWith(QStringLiteral(".pkg.tar.xz")) ||
        lower.endsWith(QStringLiteral(".pkg.tar.gz"))) {
        m_alpm.installLocalPackage(localPath, [this](bool ok) {
            if (ok) refreshInstalled();
        });
    } else if (lower.endsWith(QStringLiteral(".appimage"))) {
        QString err;
        const bool ok = m_appImage.installAppImage(localPath, &err);
        if (!ok) m_errorLogModel.addLog(QStringLiteral("Local Installer"), err);
        emit toastRequested(ok ? QStringLiteral("AppImage installed to ~/Applications") : err, !ok);
        if (ok) refreshInstalled();
    } else if (lower.endsWith(QStringLiteral(".plasmoid"))) {
        m_kdeWidgets.installWidgetArchive(localPath, [this](bool ok) {
            if (ok) refreshWidgets();
        });
    } else if (lower.endsWith(QStringLiteral(".tar.gz")) ||
               lower.endsWith(QStringLiteral(".tar.xz")) ||
               lower.endsWith(QStringLiteral(".tar.zst")) ||
               lower.endsWith(QStringLiteral(".tgz"))) {
        m_tarball.installTarball(localPath, [this](bool ok) { if (ok) refreshInstalled(); });
    } else {
        emit toastRequested(QStringLiteral("Unsupported file format"), true);
    }
}

void AppController::removeWidget(const QString &pluginId) {
    m_kdeWidgets.removeWidget(pluginId, [this](bool ok) {
        if (ok) refreshWidgets();
    });
}

void AppController::runMaintenanceTask(const QString &taskId) {
    if (taskId == QStringLiteral("clean_flatpak_user") || taskId == QStringLiteral("clean_flatpak_system")) {
        m_flatpak.uninstallUnused(taskId == QStringLiteral("clean_flatpak_user"), [this](bool) { refreshHealth(); });
        return;
    }
    m_maintenance.runTask(taskId, [this](bool) {
        refreshHealth();
    });
}

void AppController::fetchArchNews() {
    QNetworkRequest req(QUrl(QStringLiteral("https://archlinux.org/feeds/news/")));
    req.setTransferTimeout(10000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("ArchDeck/") + QCoreApplication::applicationVersion());
    QNetworkReply *reply = m_network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            return;
        }
        QVariantList items;
        QXmlStreamReader xml(reply->readAll());
        bool inItem = false;
        QString title, link, pubDate;
        while (!xml.atEnd()) {
            xml.readNext();
            if (xml.isStartElement()) {
                if (xml.name() == QLatin1String("item")) {
                    inItem = true;
                    title.clear();
                    link.clear();
                    pubDate.clear();
                } else if (inItem) {
                    if (xml.name() == QLatin1String("title")) title = xml.readElementText();
                    else if (xml.name() == QLatin1String("link")) link = xml.readElementText();
                    else if (xml.name() == QLatin1String("pubDate")) pubDate = xml.readElementText();
                }
            } else if (xml.isEndElement() && xml.name() == QLatin1String("item") && inItem) {
                items.append(QVariantMap{
                    {QStringLiteral("title"), title},
                    {QStringLiteral("link"), link},
                    {QStringLiteral("pubDate"), pubDate}
                });
                inItem = false;
                if (items.size() >= 5) break;
            }
        }
        m_archNews = items;
        emit archNewsChanged();
    });
}

QVariantMap AppController::getPackageDetails(const QString &pkgId, const QString &source) const {
    QVariantMap details;
    if (source == QStringLiteral("pacman") || source == QStringLiteral("foreign")) {
        details.insert(QStringLiteral("dependsOn"), m_alpm.dependsOn(pkgId));
        details.insert(QStringLiteral("requiredBy"), m_alpm.requiredBy(pkgId));
        details.insert(QStringLiteral("installedFiles"), m_alpm.installedFiles(pkgId));
    } else if (source == QStringLiteral("aur")) {
        details.insert(QStringLiteral("requiredBy"), m_alpm.requiredBy(pkgId));
    } else if (source == QStringLiteral("kde_store")) {
        details = m_kdeWidgets.storeDetails(pkgId);
    }
    return details;
}

void AppController::fetchAurPkgbuild(const QString &pkgId) {
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcher<QString>::finished, this, [this, watcher, pkgId]() {
        const QString content = watcher->result();
        watcher->deleteLater();
        emit aurPkgbuildLoaded(pkgId, content.isEmpty() ? QStringLiteral("PKGBUILD unavailable.") : content);
    });
    watcher->setFuture(QtConcurrent::run(&m_pool, [this, pkgId]() {
        return m_aur.fetchPkgbuild(pkgId);
    }));
}

void AppController::openPacnewDiff(const QString &pacnewPath) {
    QString origPath = pacnewPath;
    if (origPath.endsWith(QStringLiteral(".pacnew"))) {
        origPath.chop(7);
    } else if (origPath.endsWith(QStringLiteral(".pacsave"))) {
        origPath.chop(8);
    }

    if (ShellRunner::commandExists(QStringLiteral("kdiff3"))) {
        QProcess::startDetached(QStringLiteral("kdiff3"), {QStringLiteral("--"), origPath, pacnewPath});
    } else if (ShellRunner::commandExists(QStringLiteral("meld"))) {
        QProcess::startDetached(QStringLiteral("meld"), {QStringLiteral("--"), origPath, pacnewPath});
    } else if (ShellRunner::commandExists(QStringLiteral("kate"))) {
        QProcess::startDetached(QStringLiteral("kate"), {QStringLiteral("--"), origPath, pacnewPath});
    } else {
        emit toastRequested(QStringLiteral("Install kdiff3, meld, or kate to merge %1").arg(pacnewPath), true);
    }
}

void AppController::checkSelfUpdate() {
    auto applyRelease = [this](const QString &tag, const QString &releaseUrl) {
        const QString cleanLatest = tag.startsWith(QLatin1Char('v')) ? tag.mid(1) : tag;
        const QVersionNumber latestVer = QVersionNumber::fromString(cleanLatest);
        const QVersionNumber currentVer = QVersionNumber::fromString(QCoreApplication::applicationVersion());
        if (latestVer.isNull() || currentVer.isNull()) {
            m_selfUpdateInfo.clear();
            emit selfUpdateInfoChanged();
            emit toastRequested(QStringLiteral("Could not compare ArchDeck release versions."), true);
            return;
        }
        const bool available = latestVer > currentVer;

        m_selfUpdateInfo = {
            {QStringLiteral("checked"), true},
            {QStringLiteral("available"), available},
            {QStringLiteral("currentVersion"), QCoreApplication::applicationVersion()},
            {QStringLiteral("latestVersion"), cleanLatest.isEmpty() ? tag : cleanLatest},
            {QStringLiteral("releaseUrl"), releaseUrl},
            {QStringLiteral("aurHelperAvailable"), !m_aur.activeHelper().isEmpty()}
        };
        emit selfUpdateInfoChanged();
        if (available) {
            emit toastRequested(QStringLiteral("ArchDeck v%1 is available!").arg(cleanLatest), false);
        }
    };

    auto checkViaRedirectFallback = [this, applyRelease]() {
        QNetworkRequest fallbackReq(QUrl(QStringLiteral("https://github.com/sadid56/ArchDeck/releases/latest")));
        fallbackReq.setTransferTimeout(10000);
        fallbackReq.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
        fallbackReq.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("ArchDeck/") + QCoreApplication::applicationVersion());
        QNetworkReply *fallbackReply = m_network.head(fallbackReq);
        connect(fallbackReply, &QNetworkReply::finished, this, [this, fallbackReply, applyRelease]() {
            fallbackReply->deleteLater();
            const QUrl location = fallbackReply->header(QNetworkRequest::LocationHeader).toUrl();
            const QString locationStr = location.isRelative()
                ? QUrl(QStringLiteral("https://github.com")).resolved(location).toString()
                : location.toString();
            const int tagIdx = locationStr.indexOf(QStringLiteral("/releases/tag/"));
            if (tagIdx != -1) {
                QString tag = locationStr.mid(tagIdx + QStringLiteral("/releases/tag/").size());
                const int qIdx = tag.indexOf(QLatin1Char('?'));
                if (qIdx != -1) {
                    tag = tag.left(qIdx);
                }
                if (!tag.isEmpty()) {
                    applyRelease(tag, locationStr);
                    return;
                }
            }
            const QString errMsg = fallbackReply->error() != QNetworkReply::NoError
                ? fallbackReply->errorString()
                : QStringLiteral("Could not resolve latest release tag.");
            emit toastRequested(QStringLiteral("Update check failed: %1").arg(errMsg), true);
        });
    };

    QNetworkRequest req(QUrl(QStringLiteral("https://api.github.com/repos/sadid56/ArchDeck/releases/latest")));
    req.setTransferTimeout(10000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("ArchDeck/") + QCoreApplication::applicationVersion());
    req.setRawHeader("Accept", "application/vnd.github+json");
    QNetworkReply *reply = m_network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, applyRelease, checkViaRedirectFallback]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (status == 403 || status == 429) {
                checkViaRedirectFallback();
                return;
            }
            emit toastRequested(QStringLiteral("Update check failed: %1").arg(reply->errorString()), true);
            return;
        }
        const auto obj = QJsonDocument::fromJson(reply->readAll()).object();
        const QString tag = obj.value(QStringLiteral("tag_name")).toString().trimmed();
        const QString releaseUrl = obj.value(QStringLiteral("html_url")).toString();
        applyRelease(tag, releaseUrl);
    });
}

void AppController::updateArchDeckViaAur() {
    if (m_aur.activeHelper().isEmpty()) {
        emit toastRequested(QStringLiteral("No AUR helper (yay/paru) found."), true);
        return;
    }
    const auto owner = ShellRunner::runSync(QStringLiteral("pacman"),
        {QStringLiteral("-Qoq"), QStringLiteral("--"), QCoreApplication::applicationFilePath()});
    const QString package = owner.stdOut.trimmed();
    if (!owner.success() || (package != QStringLiteral("archdeck-git") && package != QStringLiteral("archdeck"))) {
        emit toastRequested(QStringLiteral("This ArchDeck executable has no recognized package owner. Open the release page to update."), true);
        return;
    }
    m_aur.installPackage(package);
}

} // namespace ArchDeck
