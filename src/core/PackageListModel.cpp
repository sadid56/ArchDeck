#include "PackageListModel.h"

namespace ArchDeck {

PackageListModel::PackageListModel(QObject *parent)
    : QAbstractListModel(parent) {}

int PackageListModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) {
        return 0;
    }
    return m_filtered.size();
}

QVariant PackageListModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_filtered.size()) {
        return {};
    }
    const auto &pkg = m_all[m_filtered[index.row()]];
    switch (role) {
    case IdRole: return pkg.id;
    case NameRole: return pkg.name;
    case VersionRole: return pkg.version;
    case NewVersionRole: return pkg.newVersion;
    case DescriptionRole: return pkg.description;
    case SourceRole: return pkg.source;
    case IconNameRole: return pkg.iconName;
    case InstallationRole: return pkg.installation;
    case RepositoryRole: return pkg.repository;
    case UrlRole: return pkg.url;
    case SizeFormattedRole: return pkg.formattedSize();
    case InstalledRole: return pkg.installed;
    case HasUpdateRole: return pkg.hasUpdate;
    case IsExplicitRole: return pkg.isExplicit;
    case DependsOnRole: return pkg.dependsOn;
    case RequiredByRole: return pkg.requiredBy;
    default: return {};
    }
}

QHash<int, QByteArray> PackageListModel::roleNames() const {
    return {
        {IdRole, "pkgId"},
        {NameRole, "name"},
        {VersionRole, "version"},
        {NewVersionRole, "newVersion"},
        {DescriptionRole, "description"},
        {SourceRole, "source"},
        {IconNameRole, "iconName"},
        {InstallationRole, "installation"},
        {RepositoryRole, "repository"},
        {UrlRole, "url"},
        {SizeFormattedRole, "sizeFormatted"},
        {InstalledRole, "installed"},
        {HasUpdateRole, "hasUpdate"},
        {IsExplicitRole, "isExplicit"},
        {DependsOnRole, "dependsOn"},
        {RequiredByRole, "requiredBy"}
    };
}

void PackageListModel::setFilterText(const QString &text) {
    if (m_filterText == text) return;
    m_filterText = text;
    rebuildFilter();
    emit filterChanged();
}

void PackageListModel::setSourceFilter(const QString &source) {
    if (m_sourceFilter == source) return;
    m_sourceFilter = source;
    rebuildFilter();
    emit filterChanged();
}

void PackageListModel::setPackages(QVector<PackageItem> packages) {
    m_all = std::move(packages);
    rebuildFilter();
}

void PackageListModel::appendPackages(const QVector<PackageItem> &packages) {
    m_all.append(packages);
    rebuildFilter();
}

void PackageListModel::clear() {
    beginResetModel();
    m_all.clear();
    m_filtered.clear();
    endResetModel();
    emit countChanged();
}

QVariantMap PackageListModel::get(int index) const {
    if (index < 0 || index >= m_filtered.size()) return {};
    const auto &pkg = m_all[m_filtered[index]];
    return {
        {QStringLiteral("pkgId"), pkg.id},
        {QStringLiteral("name"), pkg.name},
        {QStringLiteral("version"), pkg.version},
        {QStringLiteral("newVersion"), pkg.newVersion},
        {QStringLiteral("description"), pkg.description},
        {QStringLiteral("source"), pkg.source},
        {QStringLiteral("iconName"), pkg.iconName},
        {QStringLiteral("installation"), pkg.installation},
        {QStringLiteral("repository"), pkg.repository},
        {QStringLiteral("url"), pkg.url},
        {QStringLiteral("sizeFormatted"), pkg.formattedSize()},
        {QStringLiteral("installed"), pkg.installed},
        {QStringLiteral("hasUpdate"), pkg.hasUpdate},
        {QStringLiteral("isExplicit"), pkg.isExplicit},
        {QStringLiteral("dependsOn"), pkg.dependsOn},
        {QStringLiteral("requiredBy"), pkg.requiredBy}
    };
}

void PackageListModel::rebuildFilter() {
    beginResetModel();
    m_filtered.clear();
    const QString query = m_filterText.trimmed();
    const bool allSources = m_sourceFilter.isEmpty() || m_sourceFilter == QStringLiteral("all");

    for (int i = 0; i < m_all.size(); ++i) {
        const auto &pkg = m_all[i];
        if (!allSources && pkg.source != m_sourceFilter) {
            continue;
        }
        if (!query.isEmpty() &&
            !pkg.name.contains(query, Qt::CaseInsensitive) &&
            !pkg.description.contains(query, Qt::CaseInsensitive) &&
            !pkg.id.contains(query, Qt::CaseInsensitive)) {
            continue;
        }
        m_filtered.append(i);
    }
    endResetModel();
    emit countChanged();
}

} // namespace ArchDeck
