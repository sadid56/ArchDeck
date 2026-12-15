#include "core/AppController.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <KStatusNotifierItem>
#include <KWindowEffects>
#include <QAction>
#include <QApplication>
#include <QCommandLineParser>
#include <QDesktopServices>
#include <QIcon>
#include <QMenu>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QTimer>
#include <QUrl>
#include <QWindow>
#include <cstdio>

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
    QCommandLineParser parser;
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption trayOption({QStringLiteral("tray"), QStringLiteral("minimized")}, i18n("Start in the system tray."));
    parser.addOption(trayOption);
    parser.process(app);
    const bool startInTray = parser.isSet(trayOption);
    QApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("archdeck")));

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
    engine.load(QUrl(QStringLiteral("qrc:/qt/qml/org/archdeck/src/qml/Main.qml")));
    if (engine.rootObjects().isEmpty()) {
        engine.loadFromModule("org.archdeck", "Main");
    }

    if (engine.rootObjects().isEmpty()) {
        std::fprintf(stderr, "ArchDeck: failed to load QML root object.\n");
        return -1;
    }

    auto *mainWindow = qobject_cast<QWindow *>(engine.rootObjects().first());
    if (mainWindow) {
        if (!startInTray) {
            KWindowEffects::enableBlurBehind(mainWindow, true);
        }
        QObject::connect(mainWindow, &QWindow::visibleChanged, &engine, [mainWindow, &engine](bool visible) {
            if (visible) {
                KWindowEffects::enableBlurBehind(mainWindow, true);
            } else {
                engine.trimComponentCache();
            }
        });
    }

    auto *tray = new KStatusNotifierItem(&app);
    tray->setIconByName(QStringLiteral("archdeck"));
    tray->setTitle(QStringLiteral("ArchDeck"));
    tray->setCategory(KStatusNotifierItem::SystemServices);
    tray->setStatus(KStatusNotifierItem::Active);
    tray->setStandardActionsEnabled(false);
    tray->setToolTipTitle(QStringLiteral("ArchDeck"));
    tray->setToolTipSubTitle(i18n("Updates have not been checked"));

    auto *trayMenu = new QMenu();
    QObject::connect(&app, &QApplication::aboutToQuit, trayMenu, &QObject::deleteLater);

    auto *statusAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("archdeck")), i18n("ArchDeck • Awaiting update check"));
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

    QObject::connect(toggleAction, &QAction::triggered, mainWindow, toggleWindow);
    QObject::connect(updatesAction, &QAction::triggered, mainWindow, [mainWindow, showWindow]() {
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

    QObject::connect(tray, &KStatusNotifierItem::activateRequested, mainWindow, [toggleWindow](bool, const QPoint &) {
        toggleWindow();
    });

    int lastNotifiedCount = 0;
    QObject::connect(controller.updatesModel(), &ArchDeck::PackageListModel::countChanged, tray,
                     [tray, statusAction, updatesAction, &controller, &lastNotifiedCount]() {
        const int count = controller.updatesModel()->count();
        if (count > 0) {
            tray->setStatus(KStatusNotifierItem::NeedsAttention);
            tray->setToolTipSubTitle(i18n("%1 update(s) available", count));
            statusAction->setText(i18n("ArchDeck • %1 update(s) available", count));
            updatesAction->setText(i18n("View Updates (%1)", count));
            if (count != lastNotifiedCount) {
                lastNotifiedCount = count;
                tray->showMessage(
                    i18n("ArchDeck Updates Available"),
                    i18n("%1 package or firmware update(s) ready.", count),
                    QStringLiteral("system-software-update"),
                    6000
                );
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
