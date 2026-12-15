#include "core/AppController.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <KStatusNotifierItem>
#include <KWindowEffects>
#include <QAction>
#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QEvent>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QIcon>
#include <QMenu>
#include <QMetaObject>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QTimer>
#include <QUrl>
#include <QWindow>
#include <cstdio>
#include <functional>
#include <memory>

class NotifActionReceiver final : public QObject {
    Q_OBJECT
public:
    NotifActionReceiver(QObject *parent, std::shared_ptr<uint> notifId, std::function<void()> onOpen)
        : QObject(parent), m_notifId(std::move(notifId)), m_onOpen(std::move(onOpen)) {}
public slots:
    void onActionInvoked(uint id, const QString &actionKey) {
        if (*m_notifId != 0 && id == *m_notifId && (actionKey == QLatin1String("default") || actionKey == QLatin1String("view"))) {
            m_onOpen();
        }
    }
private:
    std::shared_ptr<uint> m_notifId;
    std::function<void()> m_onOpen;
};

int main(int argc, char *argv[]) {
    QApplication app(argc, argv);

    KLocalizedString::setApplicationDomain("archdeck");
    KAboutData aboutData(
        QStringLiteral("archdeck"),
        i18n("ArchDeck"),
        QStringLiteral(ARCHDECK_VERSION),
        i18n("Unified Package & Application Manager for Arch Linux / KDE Plasma"),
        KAboutLicense::MIT,
        i18n("© 2026 Sadid")
    );
    KAboutData::setApplicationData(aboutData);
    QGuiApplication::setDesktopFileName(QStringLiteral("archdeck"));
    QCommandLineParser parser;
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption trayOption({QStringLiteral("tray"), QStringLiteral("minimized")}, i18n("Start in the system tray."));
    const QCommandLineOption devOption({QStringLiteral("dev")}, i18n("Enable live QML hot-reload from the source tree."));
    parser.addOption(trayOption);
    parser.addOption(devOption);
    parser.process(app);
    const bool startInTray = parser.isSet(trayOption);
    const bool devMode = parser.isSet(devOption) || qEnvironmentVariableIntValue("ARCHDECK_DEV") == 1;
    QIcon appIcon = QIcon::fromTheme(QStringLiteral("archdeck"));
    if (appIcon.isNull()) {
        appIcon = QIcon(QStringLiteral(":/icons/archdeck_icon.svg"));
    }
    QApplication::setWindowIcon(appIcon);

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    ArchDeck::AppController controller;

    auto updateExitBehavior = [&]() {
        app.setQuitOnLastWindowClosed(!controller.settings()->minimizeToTray() && !controller.shellRunner()->isRunning());
    };
    updateExitBehavior();
    QObject::connect(controller.settings(), &ArchDeck::SettingsManager::settingsChanged, &app, updateExitBehavior);
    QObject::connect(controller.shellRunner(), &ArchDeck::ShellRunner::runningChanged, &app, updateExitBehavior);

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    engine.rootContext()->setContextProperty(QStringLiteral("startInTray"), startInTray);
    engine.rootContext()->setContextProperty(QStringLiteral("appController"), &controller);
    const QString devQmlDir = QStringLiteral(ARCHDECK_SOURCE_DIR "/src/qml");
    const QString devMainQml = devQmlDir + QStringLiteral("/Main.qml");
    const bool useDevQml = devMode && QFileInfo::exists(devMainQml);

    QPointer<QWindow> mainWindow;
    auto applyBlur = [](QWindow *window) {
        if (!window) {
            return;
        }
        KWindowEffects::enableBlurBehind(window, true);
        KWindowEffects::enableBackgroundContrast(window, true);
    };

    class BlurExposeFilter final : public QObject {
    public:
        BlurExposeFilter(QWindow *window, std::function<void(QWindow *)> fn)
            : QObject(window), m_window(window), m_fn(std::move(fn)) {}
    protected:
        bool eventFilter(QObject *watched, QEvent *event) override {
            if (watched == m_window && (event->type() == QEvent::Expose || event->type() == QEvent::Show || event->type() == QEvent::PlatformSurface)) {
                if (m_window && m_window->isVisible()) {
                    m_fn(m_window);
                }
            }
            return QObject::eventFilter(watched, event);
        }
    private:
        QPointer<QWindow> m_window;
        std::function<void(QWindow *)> m_fn;
    };

    auto bindMainWindow = [&mainWindow, &engine, startInTray, applyBlur]() {
        if (engine.rootObjects().isEmpty()) {
            return;
        }
        mainWindow = qobject_cast<QWindow *>(engine.rootObjects().first());
        if (!mainWindow) {
            return;
        }
        mainWindow->installEventFilter(new BlurExposeFilter(mainWindow, applyBlur));
        if (!startInTray && mainWindow->isVisible()) {
            QTimer::singleShot(0, mainWindow, [mainWindow, applyBlur]() { applyBlur(mainWindow); });
            QTimer::singleShot(120, mainWindow, [mainWindow, applyBlur]() { applyBlur(mainWindow); });
        }
        QObject::connect(mainWindow, &QWindow::visibleChanged, &engine, [mainWindow, &engine, applyBlur](bool visible) {
            if (!mainWindow) {
                return;
            }
            if (visible) {
                QTimer::singleShot(0, mainWindow, [mainWindow, applyBlur]() { applyBlur(mainWindow); });
                QTimer::singleShot(120, mainWindow, [mainWindow, applyBlur]() { applyBlur(mainWindow); });
            } else {
                engine.trimComponentCache();
            }
        });
    };

    auto loadQml = [&]() {
        if (useDevQml) {
            engine.load(QUrl::fromLocalFile(devMainQml));
        } else {
            engine.load(QUrl(QStringLiteral("qrc:/qt/qml/org/archdeck/src/qml/Main.qml")));
            if (engine.rootObjects().isEmpty()) {
                engine.loadFromModule("org.archdeck", "Main");
            }
        }
        bindMainWindow();
    };

    loadQml();

    if (engine.rootObjects().isEmpty()) {
        std::fprintf(stderr, "ArchDeck: failed to load QML root object.\n");
        return -1;
    }

    if (useDevQml) {
        std::fprintf(stderr, "ArchDeck [dev]: watching %s for QML hot-reload.\n", qPrintable(devQmlDir));
        auto *watcher = new QFileSystemWatcher(&app);
        auto registerWatchPaths = [watcher, &devQmlDir]() {
            const bool prevBlocked = watcher->blockSignals(true);
            watcher->addPath(devQmlDir);
            QDirIterator it(devQmlDir, QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
            while (it.hasNext()) {
                const QString path = it.next();
                if (it.fileInfo().isDir() || path.endsWith(QStringLiteral(".qml"))) {
                    watcher->addPath(path);
                }
            }
            watcher->blockSignals(prevBlocked);
        };
        registerWatchPaths();

        auto *reloadTimer = new QTimer(&app);
        reloadTimer->setSingleShot(true);
        reloadTimer->setInterval(300);
        QObject::connect(reloadTimer, &QTimer::timeout, &app, [&engine, &mainWindow, &loadQml, registerWatchPaths]() {
            registerWatchPaths();
            std::fprintf(stderr, "ArchDeck [dev]: reloading QML...\n");
            const auto roots = engine.rootObjects();
            for (QObject *obj : roots) {
                if (auto *win = qobject_cast<QWindow *>(obj)) {
                    win->hide();
                }
                obj->deleteLater();
            }
            mainWindow.clear();
            engine.clearComponentCache();
            loadQml();
        });

        auto scheduleReload = [reloadTimer]() { reloadTimer->start(); };
        QObject::connect(watcher, &QFileSystemWatcher::fileChanged, &app, scheduleReload);
        QObject::connect(watcher, &QFileSystemWatcher::directoryChanged, &app, scheduleReload);
    }

    auto *tray = new KStatusNotifierItem(&app);
    auto updateTrayIcon = [tray, &controller, appIcon]() {
        const QString style = controller.settings()->trayIconStyle();
        if (style == QStringLiteral("colorful")) {
            tray->setIconByPixmap(appIcon);
        } else if (style == QStringLiteral("system")) {
            tray->setIconByName(QStringLiteral("system-software-update"));
        } else if (style == QStringLiteral("custom")) {
            const QString customPath = controller.settings()->customTrayIconPath();
            if (!customPath.isEmpty() && QFileInfo::exists(customPath)) {
                tray->setIconByPixmap(QIcon(customPath));
                return;
            }
            tray->setIconByPixmap(QIcon(QStringLiteral(":/icons/archdeck_tray.svg")));
        } else {
            tray->setIconByPixmap(QIcon(QStringLiteral(":/icons/archdeck_tray.svg")));
        }
    };
    updateTrayIcon();
    QObject::connect(controller.settings(), &ArchDeck::SettingsManager::settingsChanged, tray, updateTrayIcon);

    class ThemeRefreshFilter final : public QObject {
    public:
        ThemeRefreshFilter(QObject *parent, std::function<void()> fn)
            : QObject(parent), m_fn(std::move(fn)) {}
    protected:
        bool eventFilter(QObject *watched, QEvent *event) override {
            if (event->type() == QEvent::ThemeChange) {
                m_fn();
            }
            return QObject::eventFilter(watched, event);
        }
    private:
        std::function<void()> m_fn;
    };
    app.installEventFilter(new ThemeRefreshFilter(&app, [&engine, updateTrayIcon]() {
        engine.trimComponentCache();
        updateTrayIcon();
    }));
    tray->setTitle(QStringLiteral("ArchDeck"));
    tray->setCategory(KStatusNotifierItem::SystemServices);
    tray->setStatus(KStatusNotifierItem::Active);
    tray->setStandardActionsEnabled(false);
    tray->setToolTipTitle(QStringLiteral("ArchDeck"));
    tray->setToolTipSubTitle(i18n("Updates have not been checked"));

    auto *trayMenu = new QMenu();
    QObject::connect(&app, &QApplication::aboutToQuit, trayMenu, &QObject::deleteLater);

    auto *statusAction = trayMenu->addAction(appIcon, i18n("ArchDeck • Awaiting update check"));
    statusAction->setEnabled(false);
    trayMenu->addSeparator();

    auto *toggleAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("window-restore")), i18n("Show / Hide ArchDeck"));
    auto *updatesAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("system-software-update")), i18n("View Updates"));
    auto *checkNowAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("view-refresh")), i18n("Check Updates & Arch News"));
    trayMenu->addSeparator();

    auto *newsAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("news-subscribe")), i18n("Latest Arch News"));
    newsAction->setVisible(false);
    QString latestNewsLink;
    trayMenu->addSeparator();

    auto *quitAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("application-exit")), i18n("Quit"));

    auto showWindow = [mainWindow]() {
        if (!mainWindow) return;
        mainWindow->show();
        mainWindow->raise();
        mainWindow->requestActivate();
    };

    auto toggleWindow = [mainWindow, showWindow]() {
        if (!mainWindow) return;
        if (mainWindow->isVisible()) {
            mainWindow->hide();
        } else {
            showWindow();
        }
    };

    QObject::connect(toggleAction, &QAction::triggered, &app, toggleWindow);
    QObject::connect(updatesAction, &QAction::triggered, &app, [mainWindow, showWindow]() {
        showWindow();
        if (mainWindow) {
            QMetaObject::invokeMethod(mainWindow, "openUpdatesPage");
        }
    });
    QObject::connect(checkNowAction, &QAction::triggered, &controller, [&controller]() {
        controller.checkUpdates();
        controller.fetchArchNews();
    });
    QObject::connect(newsAction, &QAction::triggered, &app, [newsAction, &controller, &latestNewsLink]() {
        if (!latestNewsLink.isEmpty()) {
            QDesktopServices::openUrl(QUrl(latestNewsLink));
            controller.settings()->markNewsAsRead(latestNewsLink);
            newsAction->setVisible(false);
        }
    });
    QObject::connect(quitAction, &QAction::triggered, &app, &QApplication::quit);
    QObject::connect(controller.shellRunner(), &ArchDeck::ShellRunner::runningChanged, quitAction, [quitAction, &controller]() {
        quitAction->setEnabled(!controller.shellRunner()->isRunning());
    });
    tray->setContextMenu(trayMenu);

    QObject::connect(tray, &KStatusNotifierItem::activateRequested, &app, [toggleWindow](bool, const QPoint &) {
        toggleWindow();
    });

    int lastNotifiedCount = 0;
    auto lastNotifId = std::make_shared<uint>(0);

    auto *notifReceiver = new NotifActionReceiver(&app, lastNotifId, [mainWindow, showWindow]() {
        showWindow();
        if (mainWindow) {
            QMetaObject::invokeMethod(mainWindow, "openUpdatesPage");
        }
    });
    QDBusConnection::sessionBus().connect(
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"),
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("ActionInvoked"),
        notifReceiver,
        SLOT(onActionInvoked(uint,QString))
    );

    QObject::connect(controller.updatesModel(), &ArchDeck::PackageListModel::countChanged, tray,
                     [tray, statusAction, updatesAction, &controller, &lastNotifiedCount, lastNotifId]() {
        const int count = controller.updatesModel()->count();
        if (count > 0) {
            tray->setStatus(KStatusNotifierItem::Active);
            tray->setToolTipSubTitle(i18n("%1 update(s) available", count));
            statusAction->setText(i18n("ArchDeck • %1 update(s) available", count));
            updatesAction->setText(i18n("View Updates (%1)", count));
            if (count != lastNotifiedCount) {
                lastNotifiedCount = count;
                QDBusInterface iface(
                    QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("/org/freedesktop/Notifications"),
                    QStringLiteral("org.freedesktop.Notifications"),
                    QDBusConnection::sessionBus()
                );
                const QStringList actions{QStringLiteral("default"), i18n("View Updates")};
                const QVariantMap hints{
                    {QStringLiteral("desktop-entry"), QStringLiteral("archdeck")}
                };
                QDBusReply<uint> reply = iface.call(
                    QStringLiteral("Notify"),
                    QStringLiteral("ArchDeck"),
                    *lastNotifId,
                    QStringLiteral("system-software-update"),
                    i18n("ArchDeck Updates Available"),
                    i18n("%1 package or firmware update(s) ready.", count),
                    actions,
                    hints,
                    6000
                );
                if (reply.isValid()) {
                    *lastNotifId = reply.value();
                } else {
                    tray->showMessage(
                        i18n("ArchDeck Updates Available"),
                        i18n("%1 package or firmware update(s) ready.", count),
                        QStringLiteral("system-software-update"),
                        6000
                    );
                }
            }
        } else {
            lastNotifiedCount = 0;
            tray->setStatus(KStatusNotifierItem::Active);
            tray->setToolTipSubTitle(i18n("No updates listed • See source status"));
            statusAction->setText(i18n("ArchDeck • No updates listed"));
            updatesAction->setText(i18n("View Updates"));
        }
    });

    auto refreshNewsTray = [newsAction, &controller, &latestNewsLink]() {
        const auto news = controller.archNews();
        if (news.isEmpty()) {
            newsAction->setVisible(false);
            return;
        }
        const auto first = news.first().toMap();
        QString title = first.value(QStringLiteral("title")).toString();
        latestNewsLink = first.value(QStringLiteral("link")).toString();
        if (latestNewsLink.isEmpty() || latestNewsLink == controller.settings()->lastReadNewsLink()) {
            newsAction->setVisible(false);
            return;
        }
        if (title.size() > 48) {
            title = title.left(45) + QStringLiteral("...");
        }
        newsAction->setText(i18n("News: %1", title));
        newsAction->setVisible(true);
    };
    QObject::connect(&controller, &ArchDeck::AppController::archNewsChanged, tray, refreshNewsTray);
    QObject::connect(controller.settings(), &ArchDeck::SettingsManager::settingsChanged, tray, refreshNewsTray);

    auto *scheduler = new QTimer(&app);
    auto configureScheduler = [scheduler, &controller]() {
        const int hours = controller.settings()->updateIntervalHours();
        if (hours <= 0) {
            scheduler->stop();
        } else {
            scheduler->start(hours * 3600 * 1000);
        }
    };
    QObject::connect(scheduler, &QTimer::timeout, &controller, [&controller]() {
        controller.checkUpdates();
        controller.fetchArchNews();
    });
    QObject::connect(controller.settings(), &ArchDeck::SettingsManager::settingsChanged, scheduler, configureScheduler);
    configureScheduler();

    if (controller.settings()->autoCheckUpdates()) {
        QTimer::singleShot(1500, &controller, [&controller]() {
            controller.checkUpdates();
            controller.fetchArchNews();
        });
    }

    return app.exec();
}

#include "main.moc"
