#include "core/AppController.h"

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <KStatusNotifierItem>
#include <KWindowEffects>
#include <QAction>
#include <QApplication>
#include <QIcon>
#include <QMenu>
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
        QStringLiteral("2.0.0"),
        i18n("Unified Package & Application Manager for Arch Linux / KDE Plasma"),
        KAboutLicense::MIT,
        i18n("© 2026 Sadid")
    );
    KAboutData::setApplicationData(aboutData);
    QApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("archdeck")));

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    ArchDeck::AppController controller;

    auto updateExitBehavior = [&]() { app.setQuitOnLastWindowClosed(!controller.settings()->minimizeToTray() && !controller.shellRunner()->isRunning()); };
    updateExitBehavior();
    QObject::connect(controller.settings(), &ArchDeck::SettingsManager::settingsChanged, &app, updateExitBehavior);
    QObject::connect(controller.shellRunner(), &ArchDeck::ShellRunner::runningChanged, &app, updateExitBehavior);

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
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
        KWindowEffects::enableBlurBehind(mainWindow, true);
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
    tray->setToolTipSubTitle(QStringLiteral("Unified Arch Linux Package Manager"));

    auto *trayMenu = new QMenu();
    auto *toggleAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("archdeck")), i18n("Show / Hide ArchDeck"));
    auto *checkUpdatesAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("system-software-update")), i18n("Check for Updates"));
    trayMenu->addSeparator();
    auto *quitAction = trayMenu->addAction(QIcon::fromTheme(QStringLiteral("application-exit")), i18n("Quit"));

    auto toggleWindow = [mainWindow]() {
        if (!mainWindow) return;
        if (mainWindow->isVisible()) {
            mainWindow->hide();
        } else {
            mainWindow->show();
            mainWindow->raise();
            mainWindow->requestActivate();
        }
    };

    QObject::connect(toggleAction, &QAction::triggered, mainWindow, toggleWindow);
    QObject::connect(checkUpdatesAction, &QAction::triggered, &controller, [&controller]() {
        controller.checkUpdates();
    });
    QObject::connect(quitAction, &QAction::triggered, &app, &QApplication::quit);
    QObject::connect(controller.shellRunner(), &ArchDeck::ShellRunner::runningChanged, quitAction, [quitAction, &controller]() {
        quitAction->setEnabled(!controller.shellRunner()->isRunning());
    });
    tray->setContextMenu(trayMenu);

    QObject::connect(tray, &KStatusNotifierItem::activateRequested, mainWindow, [toggleWindow](bool, const QPoint &) {
        toggleWindow();
    });

    if (controller.settings()->autoCheckUpdates()) {
        QTimer::singleShot(1500, &controller, &ArchDeck::AppController::checkUpdates);
    }

    return app.exec();
}
