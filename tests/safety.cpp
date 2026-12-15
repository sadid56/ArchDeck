#include "services/AppImageService.h"
#include "services/TarballService.h"
#include <QApplication>
#include <QDialog>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QTemporaryDir>
#include <QTimer>
#include <cstdio>

using namespace ArchDeck;
namespace {
bool writeFile(const QString &path, const QByteArray &data) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(data) == data.size();
}
QByteArray contents(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray{};
}
}
#define CHECK(condition) do { if (!(condition)) { std::fprintf(stderr, "Failed line %d: %s\n", __LINE__, #condition); return 1; } } while (false)

int main(int argc, char **argv) {
    QTemporaryDir temp;
    CHECK(temp.isValid());
    qputenv("HOME", temp.path().toUtf8());
    qputenv("XDG_DATA_HOME", temp.filePath(QStringLiteral("data")).toUtf8());
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM")) {
        qputenv("QT_QPA_PLATFORM", "offscreen");
    }
    QApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    AppImageService images;
    QString error;
    const QString source = temp.filePath(QStringLiteral("Editor.AppImage"));
    const QString installed = images.applicationsDir() + QStringLiteral("/Editor.AppImage");
    CHECK(writeFile(source, "version one"));
    CHECK(images.installAppImage(source, &error));
    CHECK(images.installAppImage(installed, &error));
    CHECK(contents(installed) == "version one");
    CHECK(writeFile(source, "version two"));
    CHECK(images.installAppImage(source, &error));
    CHECK(contents(installed) == "version two");
    const QString sibling = images.applicationsDir() + QStringLiteral("/Editor.txt");
    CHECK(writeFile(sibling, "keep"));
    CHECK(!images.removeAppImage(QStringLiteral("../Editor.AppImage"), &error));
    CHECK(images.removeAppImage(QStringLiteral("Editor.AppImage"), &error));
    CHECK(contents(sibling) == "keep");

    ShellRunner runner;
    QEventLoop loop;
    int completions = 0;
    bool succeeded = true;
    QTimer timeout;
    timeout.setSingleShot(true);
    QObject::connect(&timeout, &QTimer::timeout, &loop, &QEventLoop::quit);
    timeout.start(8000);
    runner.runStreaming("Missing executable", "/no/such/archdeck-program", {}, [&](bool ok, int) {
        ++completions;
        succeeded = ok;
        loop.quit();
    });
    if (completions == 0) loop.exec();
    CHECK(completions == 1 && !succeeded && !runner.isRunning());

    if (qEnvironmentVariable("QT_QPA_PLATFORM") != QStringLiteral("offscreen")) {
        for (const auto &program : {QStringLiteral("/bin/false"), QStringLiteral("/bin/true")}) {
            int callbacks = 0;
            runner.runInteractive("Interactive test", program, {}, [&](bool ok) {
                ++callbacks;
                succeeded = ok;
                loop.quit();
            });
            timeout.start(8000);
            if (callbacks == 0) loop.exec();
            CHECK(callbacks == 1 && succeeded == (program == QStringLiteral("/bin/true")));
            CHECK(!runner.isRunning());
            for (auto *widget : QApplication::topLevelWidgets())
                if (auto *dialog = qobject_cast<QDialog *>(widget)) dialog->close();
            app.processEvents();
        }
    }

    const QString archive = temp.filePath(QStringLiteral("tools.tgz"));
    CHECK(ShellRunner::runSync("bsdtar", {"-czf", archive, "-C", temp.path(), "Editor.AppImage"}).success());
    TarballService tar(&runner);
    tar.installTarball(archive, [&](bool ok) { succeeded = ok; loop.quit(); });
    timeout.start(8000);
    loop.exec();
    CHECK(succeeded);
    auto installedTools = tar.listInstalled();
    CHECK(installedTools.size() == 1);
    CHECK(contents(installedTools.first().repository + "/Editor.AppImage") == "version two");
    CHECK(!tar.remove(QStringLiteral("../")));
    CHECK(tar.remove(installedTools.first().id));
    CHECK(tar.listInstalled().isEmpty());
    CHECK(writeFile(archive, "invalid archive"));
    tar.installTarball(archive, [&](bool ok) { succeeded = ok; loop.quit(); });
    timeout.start(8000);
    loop.exec();
    CHECK(!succeeded && tar.listInstalled().isEmpty());
    return 0;
}
