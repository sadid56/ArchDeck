#include "core/AppController.h"
#include <KLocalizedQmlContext>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlError>
#include <QQuickStyle>
#include <QTemporaryDir>
#include <QTimer>
#include <cstdio>

int main(int argc, char **argv) {
    QTemporaryDir home;
    if (!home.isValid() || argc != 2) return 1;
    qputenv("HOME", home.path().toUtf8());
    qputenv("XDG_CONFIG_HOME", home.filePath("config").toUtf8());
    qputenv("XDG_DATA_HOME", home.filePath("data").toUtf8());
    QApplication app(argc, argv);
    QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    ArchDeck::AppController controller;
    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    engine.rootContext()->setContextProperty(QStringLiteral("appController"), &controller);
    bool failed = false;
    QObject::connect(&engine, &QQmlEngine::warnings, &app, [&](const QList<QQmlError> &warnings) {
        for (const auto &warning : warnings) {
            if (warning.url().path().contains(QStringLiteral("/src/qml/"))) {
                std::fprintf(stderr, "QML warning: %s\n", qPrintable(warning.toString()));
                failed = true;
            }
        }
    });
    engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    if (engine.rootObjects().isEmpty()) return 1;
    auto *window = engine.rootObjects().first();
    int page = 0;
    QTimer navigate;
    navigate.setInterval(150);
    QObject::connect(&navigate, &QTimer::timeout, &app, [&]() {
        if (page == 10) { app.exit(failed ? 1 : 0); return; }
        if (!QMetaObject::invokeMethod(window, "switchPage", Q_ARG(QVariant, QVariant(page++)))) app.exit(1);
    });
    navigate.start();
    return app.exec();
}
