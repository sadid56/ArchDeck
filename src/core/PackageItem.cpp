#include "PackageItem.h"

namespace ArchDeck {

QString PackageItem::formattedSize() const {
    if (installedSizeBytes <= 0) {
        return QStringLiteral("—");
    }
    constexpr double kb = 1024.0;
    constexpr double mb = kb * 1024.0;
    constexpr double gb = mb * 1024.0;
    if (installedSizeBytes >= gb) {
        return QString::number(installedSizeBytes / gb, 'f', 2) + QStringLiteral(" GiB");
    }
    if (installedSizeBytes >= mb) {
        return QString::number(installedSizeBytes / mb, 'f', 1) + QStringLiteral(" MiB");
    }
    if (installedSizeBytes >= kb) {
        return QString::number(installedSizeBytes / kb, 'f', 0) + QStringLiteral(" KiB");
    }
    return QString::number(installedSizeBytes) + QStringLiteral(" B");
}

} // namespace ArchDeck
