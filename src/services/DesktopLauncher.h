#pragma once

#include <QString>
#include <QSaveFile>

namespace ArchDeck {
// A desktop entry occupies one line per key. Exec has a second quoting layer.
inline bool writeDesktopLauncher(const QString &path, QString name, QString executable, QString icon) {
    for (const auto &value : {name, executable, icon}) {
        for (const QChar ch : value)
            if (ch.category() == QChar::Other_Control) return false;
    }
    name.replace(QStringLiteral("\\"), QStringLiteral("\\\\"));
    icon.replace(QStringLiteral("\\"), QStringLiteral("\\\\"));
    executable.replace(QStringLiteral("\\"), QStringLiteral("\\\\\\\\"));
    for (const QChar ch : QStringLiteral("\"$`"))
        executable.replace(QString(ch), QStringLiteral("\\\\") + ch);
    executable.replace(QStringLiteral("%"), QStringLiteral("%%"));
    const auto entry = QStringLiteral("[Desktop Entry]\nType=Application\nName=%1\nExec=\"%2\"\nIcon=%3\nCategories=Utility;\n")
        .arg(name, executable, icon).toUtf8();
    QSaveFile output(path);
    return output.open(QIODevice::WriteOnly) && output.write(entry) == entry.size() && output.commit();
}
}
