#pragma once

#include "core/ErrorLogModel.h"
#include "core/PackageListModel.h"
#include "core/SettingsManager.h"
#include "core/ShellRunner.h"
#include "services/AlpmService.h"
#include "services/AppImageService.h"
#include "services/AurService.h"
#include "services/FirmwareService.h"
#include "services/FlatpakService.h"
#include "services/KdeWidgetsService.h"
#include "services/MaintenanceService.h"
#include "services/SecurityService.h"
#include "services/TarballService.h"
#include <QObject>
#include <QThreadPool>
#include <QNetworkAccessManager>
#include <QVariantList>
#include <QVariantMap>

namespace ArchDeck {

class AppController : public QObject {
    Q_OBJECT
    Q_PROPERTY(PackageListModel* installedModel READ installedModel CONSTANT)
    Q_PROPERTY(PackageListModel* exploreModel READ exploreModel CONSTANT)
    Q_PROPERTY(PackageListModel* updatesModel READ updatesModel CONSTANT)
    Q_PROPERTY(PackageListModel* widgetsModel READ widgetsModel CONSTANT)
    Q_PROPERTY(ErrorLogModel* errorLogModel READ errorLogModel CONSTANT)
    Q_PROPERTY(ShellRunner* shellRunner READ shellRunner CONSTANT)
    Q_PROPERTY(SettingsManager* settings READ settings CONSTANT)
    Q_PROPERTY(QStringList updateStatus READ updateStatus NOTIFY updateStatusChanged)
    Q_PROPERTY(bool busy READ isBusy NOTIFY busyChanged)
    Q_PROPERTY(QVariantMap healthSummary READ healthSummary NOTIFY healthSummaryChanged)
    Q_PROPERTY(QVariantMap securityAudit READ securityAudit NOTIFY securityAuditChanged)
    Q_PROPERTY(QVariantList archNews READ archNews NOTIFY archNewsChanged)
    Q_PROPERTY(QVariantMap selfUpdateInfo READ selfUpdateInfo NOTIFY selfUpdateInfoChanged)
    Q_PROPERTY(bool widgetsHasMore READ widgetsHasMore NOTIFY widgetsPaginationChanged)
    Q_PROPERTY(bool widgetsLoadingMore READ widgetsLoadingMore NOTIFY widgetsPaginationChanged)

public:
    explicit AppController(QObject *parent = nullptr);

    ~AppController() override;

    PackageListModel *installedModel() { return &m_installedModel; }
    PackageListModel *exploreModel() { return &m_exploreModel; }
    PackageListModel *updatesModel() { return &m_updatesModel; }
    PackageListModel *widgetsModel() { return &m_widgetsModel; }
    ErrorLogModel *errorLogModel() { return &m_errorLogModel; }
    ShellRunner *shellRunner() { return &m_shellRunner; }
    SettingsManager *settings() { return &m_settings; }

    QStringList updateStatus() const { return m_updateStatus; }
    bool isBusy() const { return m_busy; }
    QVariantMap healthSummary() const { return m_healthSummary; }
    QVariantMap securityAudit() const { return m_securityAudit; }
    QVariantList archNews() const { return m_archNews; }
    QVariantMap selfUpdateInfo() const { return m_selfUpdateInfo; }
    bool widgetsHasMore() const { return m_widgetsHasMore; }
    bool widgetsLoadingMore() const { return m_widgetsLoadingMore; }

    Q_INVOKABLE void refreshInstalled();
    Q_INVOKABLE void searchPackages(const QString &query);
    Q_INVOKABLE void checkUpdates();
    Q_INVOKABLE void refreshWidgets();
    Q_INVOKABLE void searchWidgets(const QString &query, bool loadMore = false);
    Q_INVOKABLE void installStoreWidget(const QString &downloadUrl, const QString &name);
    Q_INVOKABLE void refreshHealth();
    Q_INVOKABLE void refreshSecurity();

    Q_INVOKABLE void installPackage(const QString &id, const QString &source, const QString &repository, const QString &scope);
    Q_INVOKABLE void removePackage(const QString &id, const QString &source, const QString &scope);
    Q_INVOKABLE QStringList getRequiredBy(const QString &pkgName, const QString &source) const;
    Q_INVOKABLE void updateSource(const QString &source, const QString &target, const QString &scope);

    Q_INVOKABLE void installLocalFile(const QString &fileUrlOrPath);
    Q_INVOKABLE void removeWidget(const QString &pluginId);
    Q_INVOKABLE void runMaintenanceTask(const QString &taskId);
    Q_INVOKABLE void fetchArchNews();
    Q_INVOKABLE QVariantMap getPackageDetails(const QString &pkgId, const QString &source) const;
    Q_INVOKABLE void fetchAurPkgbuild(const QString &pkgId);
    Q_INVOKABLE void openPacnewDiff(const QString &pacnewPath);
    Q_INVOKABLE void checkSelfUpdate();
    Q_INVOKABLE void updateArchDeckViaAur();

signals:
    void busyChanged();
    void updateStatusChanged();
    void healthSummaryChanged();
    void securityAuditChanged();
    void archNewsChanged();
    void selfUpdateInfoChanged();
    void widgetsPaginationChanged();
    void aurPkgbuildLoaded(const QString &pkgId, const QString &pkgbuild);
    void toastRequested(const QString &message, bool isError);

private:
    void setBusy(bool busy);

    SettingsManager m_settings;
    ShellRunner m_shellRunner;
    ErrorLogModel m_errorLogModel;

    PackageListModel m_installedModel;
    PackageListModel m_exploreModel;
    PackageListModel m_updatesModel;
    PackageListModel m_widgetsModel;

    AlpmService m_alpm;
    AurService m_aur;
    FlatpakService m_flatpak;
    AppImageService m_appImage;
    TarballService m_tarball;
    FirmwareService m_firmware;
    KdeWidgetsService m_kdeWidgets;
    MaintenanceService m_maintenance;
    SecurityService m_security;

    quint64 m_searchGeneration = 0;
    quint64 m_installedGeneration = 0;
    int m_widgetSearchGeneration = 0;
    int m_widgetPage = 0;
    QString m_widgetQuery;
    bool m_widgetsHasMore = false;
    bool m_widgetsLoadingMore = false;
    QString m_taskOutput;
    QStringList m_updateStatus;
    bool m_checking = false;
    int m_pending = 0;
    bool m_busy = false;
    QVariantMap m_healthSummary;
    QVariantMap m_securityAudit;
    QVariantList m_archNews;
    QVariantMap m_selfUpdateInfo;
    QNetworkAccessManager m_network;
    QThreadPool m_pool;
};

} // namespace ArchDeck
