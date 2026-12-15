#include "KdeWidgetsService.h"
#include <KPackage/PackageLoader>
#include <KPluginMetaData>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUrl>
#include <QUrlQuery>

namespace ArchDeck {

namespace {

struct WidgetArchiveMeta {
    QString pluginId;
    QString apiMinVersion;
    QStringList depends;
};

WidgetArchiveMeta inspectPlasmoidArchive(const QString &filePath) {
    WidgetArchiveMeta info;
    const QString absPath = QFileInfo(filePath).absoluteFilePath();
    const auto res = ShellRunner::runSync(
        QStringLiteral("bsdtar"),
        {QStringLiteral("-xOf"), absPath, QStringLiteral("metadata.json")},
        5000);
    if (!res.success() || res.stdOut.trimmed().isEmpty()) {
        return info;
    }

    const auto obj = QJsonDocument::fromJson(res.stdOut.toUtf8()).object();
    const auto kplugin = obj.value(QStringLiteral("KPlugin")).toObject();
    info.pluginId = kplugin.value(QStringLiteral("Id")).toString();
    info.apiMinVersion = obj.value(QStringLiteral("X-Plasma-API-Minimum-Version")).toString();

    const auto depsVal = obj.value(QStringLiteral("X-KDE-PluginInfo-Depends"));
    if (depsVal.isArray()) {
        for (const auto &d : depsVal.toArray()) {
            const QString dep = d.toString().trimmed();
            if (!dep.isEmpty()) info.depends.append(dep);
        }
    }
    return info;
}

bool isAppletInstalled(const QString &pluginId) {
    if (pluginId.isEmpty()) return false;
    const auto applets = KPackage::PackageLoader::self()->listPackages(QStringLiteral("Plasma/Applet"));
    for (const KPluginMetaData &meta : applets) {
        if (meta.pluginId() == pluginId) {
            return true;
        }
    }
    return false;
}

} // namespace

KdeWidgetsService::KdeWidgetsService(ShellRunner *runner, QObject *parent)
    : QObject(parent)
    , m_runner(runner) {}

QVector<PackageItem> KdeWidgetsService::listInstalledWidgets() const {
    QVector<PackageItem> items;
    const auto applets = KPackage::PackageLoader::self()->listPackages(QStringLiteral("Plasma/Applet"));
    for (const KPluginMetaData &meta : applets) {
        PackageItem item;
        item.id = meta.pluginId();
        item.name = meta.name().isEmpty() ? meta.pluginId() : meta.name();
        item.version = meta.version();
        item.description = meta.description();
        item.iconName = meta.iconName().isEmpty() ? QStringLiteral("plasma") : meta.iconName();
        item.source = QStringLiteral("kde_widget");
        const auto userRoot = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
            + QStringLiteral("/plasma/plasmoids/");
        item.repository = QFileInfo(meta.fileName()).absoluteFilePath().startsWith(userRoot)
            ? QStringLiteral("User widget") : QStringLiteral("System widget");
        item.installed = true;
        items.append(std::move(item));
    }
    return items;
}

void KdeWidgetsService::installWidgetArchive(const QString &filePath, std::function<void(bool)> done) {
    const QString absPath = QFileInfo(filePath).absoluteFilePath();
    const WidgetArchiveMeta meta = inspectPlasmoidArchive(absPath);
    if (!meta.apiMinVersion.isEmpty() && meta.apiMinVersion.startsWith(QLatin1Char('5'))) {
        emit m_runner->outputLine(
            QStringLiteral("Warning: This widget targets Plasma 5 (X-Plasma-API-Minimum-Version=%1) and may not work on Plasma 6.").arg(meta.apiMinVersion),
            true);
    }
    if (!meta.depends.isEmpty()) {
        emit m_runner->outputLine(
            QStringLiteral("Widget declared dependencies: %1").arg(meta.depends.join(QStringLiteral(", "))),
            false);
    }

    const bool alreadyInstalled = isAppletInstalled(meta.pluginId);
    const QString flag = alreadyInstalled ? QStringLiteral("-u") : QStringLiteral("-i");
    const QString label = alreadyInstalled
        ? QStringLiteral("Upgrade KDE Widget")
        : QStringLiteral("Install KDE Widget");

    m_runner->runStreaming(
        label,
        QStringLiteral("kpackagetool6"),
        {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), flag, absPath},
        [this, absPath, alreadyInstalled, done](bool ok, int) {
            if (!ok && !alreadyInstalled) {
                m_runner->runStreaming(
                    QStringLiteral("Upgrade KDE Widget (fallback)"),
                    QStringLiteral("kpackagetool6"),
                    {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), QStringLiteral("-u"), absPath},
                    [done](bool upgradeOk, int) { if (done) done(upgradeOk); });
                return;
            }
            if (done) done(ok);
        });
}

QVariantMap KdeWidgetsService::storeDetails(const QString &widgetId) const {
    return m_storeMetadata.value(widgetId);
}

void KdeWidgetsService::fetchStoreWidgets(QNetworkAccessManager &network,
                                          const QString &query,
                                          int page,
                                          int pageSize,
                                          std::function<void(QVector<PackageItem> items, bool hasMore, QString error)> done) {
    auto extractRoot = [](const QJsonObject &root) -> QJsonObject {
        return root.contains(QStringLiteral("ocs")) ? root.value(QStringLiteral("ocs")).toObject() : root;
    };

    auto extractArray = [](const QJsonObject &ocs, const QString &fallbackKey) -> QJsonArray {
        const QJsonValue dataVal = ocs.value(QStringLiteral("data"));
        if (dataVal.isArray()) {
            return dataVal.toArray();
        }
        if (dataVal.isObject()) {
            const QJsonValue inner = dataVal.toObject().value(fallbackKey);
            if (inner.isArray()) {
                return inner.toArray();
            }
            if (inner.isObject()) {
                return QJsonArray{inner.toObject()};
            }
        }
        return {};
    };

    auto fetchPage = [this, &network, query, page, pageSize, done, extractRoot, extractArray](const QString &catId) {
        QUrl url(QStringLiteral("https://api.kde-look.org/ocs/v1/content/data"));
        QUrlQuery q;
        if (!catId.isEmpty()) {
            q.addQueryItem(QStringLiteral("categories"), catId);
        }
        if (!query.trimmed().isEmpty()) {
            q.addQueryItem(QStringLiteral("search"), query.trimmed());
        }
        q.addQueryItem(QStringLiteral("sortmode"), QStringLiteral("high"));
        q.addQueryItem(QStringLiteral("page"), QString::number(page));
        q.addQueryItem(QStringLiteral("pagesize"), QString::number(pageSize));
        q.addQueryItem(QStringLiteral("format"), QStringLiteral("json"));
        url.setQuery(q);

        QNetworkRequest req(url);
        req.setTransferTimeout(12000);
        req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("ArchDeck/1.0"));
        QNetworkReply *reply = network.get(req);
        connect(reply, &QNetworkReply::finished, this, [this, reply, page, pageSize, done, extractRoot, extractArray]() {
            reply->deleteLater();
            if (reply->error() != QNetworkReply::NoError) {
                done({}, false, reply->errorString());
                return;
            }
            const auto ocs = extractRoot(QJsonDocument::fromJson(reply->readAll()).object());
            int totalItems = ocs.value(QStringLiteral("totalitems")).toVariant().toInt();
            if (totalItems <= 0) {
                totalItems = ocs.value(QStringLiteral("meta")).toObject().value(QStringLiteral("totalitems")).toVariant().toInt();
            }

            QSet<QString> installedNames;
            for (const auto &inst : listInstalledWidgets()) {
                installedNames.insert(inst.name.toLower());
                installedNames.insert(inst.id.toLower());
            }

            QVector<PackageItem> items;
            const auto dataArr = extractArray(ocs, QStringLiteral("content"));
            for (const auto &val : dataArr) {
                const auto obj = val.toObject();
                PackageItem item;
                item.id = obj.value(QStringLiteral("id")).toVariant().toString();
                item.name = obj.value(QStringLiteral("name")).toString().trimmed();
                if (item.name.isEmpty()) continue;
                item.version = obj.value(QStringLiteral("version")).toString().trimmed();
                item.description = obj.value(QStringLiteral("summary")).toString().trimmed();
                if (item.description.isEmpty()) {
                    item.description = obj.value(QStringLiteral("description")).toString().trimmed();
                }
                const QString preview = obj.value(QStringLiteral("smallpreviewpic1")).toString().trimmed();
                const QString largePreview = obj.value(QStringLiteral("previewpic1")).toString().trimmed();
                item.iconName = preview.isEmpty() ? QStringLiteral("plasma") : preview;
                item.source = QStringLiteral("kde_store");
                item.repository = QStringLiteral("KDE Store");
                const qint64 sizeKb = obj.value(QStringLiteral("downloadsize1")).toVariant().toLongLong();
                if (sizeKb > 0) {
                    item.installedSizeBytes = sizeKb * 1024;
                }
                item.url = obj.value(QStringLiteral("downloadlink1")).toString().trimmed();
                const QString detailPage = obj.value(QStringLiteral("detailpage")).toString().trimmed();
                if (item.url.isEmpty()) {
                    item.url = detailPage;
                }
                item.installed = installedNames.contains(item.name.toLower());

                const QString changedRaw = obj.value(QStringLiteral("changed")).toString().trimmed();
                const QString lastUpdated = changedRaw.size() >= 10 ? changedRaw.left(10) : changedRaw;
                m_storeMetadata.insert(item.id, {
                    {QStringLiteral("author"), obj.value(QStringLiteral("personid")).toString().trimmed()},
                    {QStringLiteral("lastUpdated"), lastUpdated},
                    {QStringLiteral("rating"), obj.value(QStringLiteral("score")).toInt()},
                    {QStringLiteral("downloads"), obj.value(QStringLiteral("downloads")).toVariant().toLongLong()},
                    {QStringLiteral("comments"), obj.value(QStringLiteral("comments")).toInt()},
                    {QStringLiteral("category"), obj.value(QStringLiteral("typename")).toString().trimmed()},
                    {QStringLiteral("storeUrl"), detailPage},
                    {QStringLiteral("previewImage"), largePreview.isEmpty() ? preview : largePreview},
                    {QStringLiteral("fullDescription"), obj.value(QStringLiteral("description")).toString().trimmed()}
                });

                items.append(std::move(item));
            }
            const bool hasMore = ((page + 1) * pageSize) < totalItems && !items.isEmpty();
            done(std::move(items), hasMore, {});
        });
    };

    if (!m_plasma6CategoryId.isEmpty()) {
        fetchPage(m_plasma6CategoryId);
        return;
    }

    QNetworkRequest catReq(QUrl(QStringLiteral("https://api.kde-look.org/ocs/v1/content/categories?format=json")));
    catReq.setTransferTimeout(10000);
    catReq.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("ArchDeck/1.0"));
    QNetworkReply *catReply = network.get(catReq);
    connect(catReply, &QNetworkReply::finished, this, [this, catReply, fetchPage, extractRoot, extractArray]() {
        catReply->deleteLater();
        QString catId = QStringLiteral("705");
        if (catReply->error() == QNetworkReply::NoError) {
            const auto ocs = extractRoot(QJsonDocument::fromJson(catReply->readAll()).object());
            const auto dataArr = extractArray(ocs, QStringLiteral("category"));
            QStringList plasma6Ids;
            for (const auto &v : dataArr) {
                const auto obj = v.toObject();
                const QString name = obj.value(QStringLiteral("name")).toString();
                const QString id = obj.value(QStringLiteral("id")).toVariant().toString();
                if (name.contains(QStringLiteral("Plasma 6 Extensions"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Applets"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Calendars"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Clocks"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Menus"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Monitoring"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Multimedia"), Qt::CaseInsensitive) ||
                    name.contains(QStringLiteral("Plasma 6 Weather"), Qt::CaseInsensitive)) {
                    if (!id.isEmpty()) plasma6Ids.append(id);
                }
            }
            if (!plasma6Ids.isEmpty()) {
                catId = plasma6Ids.join(QLatin1Char('x'));
            }
        }
        m_plasma6CategoryId = catId;
        fetchPage(catId);
    });
}

void KdeWidgetsService::installStoreWidget(QNetworkAccessManager &network,
                                           const QString &downloadUrl,
                                           const QString &name,
                                           std::function<void(bool)> done) {
    if (downloadUrl.isEmpty()) {
        if (done) done(false);
        return;
    }
    QNetworkRequest req{QUrl(downloadUrl)};
    req.setTransferTimeout(30000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("ArchDeck/1.0"));
    QNetworkReply *reply = network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, name, done]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            emit m_runner->taskFinished(QStringLiteral("Download Widget: ") + name, false, reply->errorString());
            if (done) done(false);
            return;
        }
        auto *temp = new QTemporaryFile(QDir::tempPath() + QStringLiteral("/archdeck-widget-XXXXXX.plasmoid"), this);
        if (!temp->open()) {
            temp->deleteLater();
            if (done) done(false);
            return;
        }
        temp->write(reply->readAll());
        temp->flush();
        const QString tempPath = temp->fileName();
        installWidgetArchive(tempPath, [temp, done](bool ok) {
            temp->deleteLater();
            if (done) done(ok);
        });
    });
}

void KdeWidgetsService::removeWidget(const QString &pluginId, std::function<void(bool)> done) {
    m_runner->runStreaming(
        QStringLiteral("Remove KDE Widget: %1").arg(pluginId),
        QStringLiteral("kpackagetool6"),
        {QStringLiteral("-t"), QStringLiteral("Plasma/Applet"), QStringLiteral("-r"), QStringLiteral("--"), pluginId},
        [done](bool ok, int) { if (done) done(ok); });
}

} // namespace ArchDeck
