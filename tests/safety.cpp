#include "services/AppImageService.h"
#include "services/TarballService.h"
#include <QApplication>
#include <QDialog>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QImage>
#include <QStandardPaths>
#include "services/DesktopLauncher.h"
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

    const QString desktop = temp.filePath(QStringLiteral("test.desktop"));
    CHECK(!writeDesktopLauncher(desktop, "Editor", "/apps/Editor", QStringLiteral("invalid\nicon")));
    CHECK(!QFile::exists(desktop));
    CHECK(writeDesktopLauncher(desktop, "Editor", "/apps/Editor 100%", "application-x-executable"));
    CHECK(contents(desktop).contains("Exec=\"/apps/Editor 100%%\""));

    if (QFileInfo::exists(QStringLiteral("/usr/bin/sqfscat")) && ShellRunner::commandExists("mksquashfs")) {
        const auto assets = temp.filePath(QStringLiteral("assets"));
        CHECK(QDir().mkpath(assets));
        QImage icon(8, 8, QImage::Format_RGB32);
        icon.fill(Qt::blue);
        CHECK(icon.save(assets + QStringLiteral("/icon.png")));
        CHECK(QFile::link(QStringLiteral("icon.png"), assets + QStringLiteral("/.DirIcon")));
        const auto fs = temp.filePath(QStringLiteral("assets.sqfs"));
        CHECK(ShellRunner::runSync("mksquashfs", {assets, fs, "-noappend", "-processors", "1"}).success());
        QByteArray header(128, '\0');
        header.replace(0, 4, QByteArray::fromHex("7f454c46"));
        header.replace(8, 3, QByteArray::fromHex("414902"));
        CHECK(writeFile(source, header + contents(fs)));
        CHECK(images.installAppImage(source, &error));
        auto listed = images.listInstalled();
        CHECK(listed.size() == 1);
        CHECK(!QImage(listed.first().iconName).isNull());
        CHECK(images.removeAppImage(QStringLiteral("Editor.AppImage"), &error));
    }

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

    CHECK(writeFile(source, "version two"));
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
    // Archive launchers should resolve a single application entry point.
    const QString bin = temp.filePath("bin");
    CHECK(QDir().mkpath(bin));
    for (const auto &name : {QStringLiteral("editor"), QStringLiteral("helper")}) {
        const auto path = QDir(bin).filePath(name);
        CHECK(writeFile(path, "test fixture"));
        CHECK(QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::ExeOwner));
    }
    for (bool single : {false, true}) {
        if (single) CHECK(QFile::remove(QDir(bin).filePath("helper")));
        CHECK(ShellRunner::runSync("bsdtar", {"-czf", archive, "-C", temp.path(), "bin"}).success());
        tar.installTarball(archive, [&](bool ok) { succeeded = ok; loop.quit(); });
        timeout.start(8000);
        loop.exec();
        CHECK(succeeded);
        const auto tools = tar.listInstalled();
        CHECK(tools.size() == 1);
        const auto launcher = QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation)
            + "/archdeck-tarball-" + tools.first().id + ".desktop";
        CHECK(QFile::exists(launcher) == single);
        CHECK(tar.remove(tools.first().id));
        CHECK(!QFile::exists(launcher));
    }
    CHECK(writeFile(archive, "invalid archive"));
    tar.installTarball(archive, [&](bool ok) { succeeded = ok; loop.quit(); });
    timeout.start(8000);
    loop.exec();
    CHECK(!succeeded && tar.listInstalled().isEmpty());
    return 0;
}
