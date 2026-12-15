#pragma once

#include "PackageItem.h"
#include <QAbstractListModel>
#include <QVector>

namespace ArchDeck {

class PackageListModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(QString filterText READ filterText WRITE setFilterText NOTIFY filterChanged)
    Q_PROPERTY(QString sourceFilter READ sourceFilter WRITE setSourceFilter NOTIFY filterChanged)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        NameRole,
        VersionRole,
        NewVersionRole,
        DescriptionRole,
        SourceRole,
        IconNameRole,
        RepositoryRole,
        InstallationRole,
        UrlRole,
        SizeFormattedRole,
        InstalledRole,
        HasUpdateRole,
        IsExplicitRole,
        DependsOnRole,
        RequiredByRole
    };

    explicit PackageListModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    bool canFetchMore(const QModelIndex &parent = QModelIndex()) const override;
    void fetchMore(const QModelIndex &parent = QModelIndex()) override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_filtered.size(); }
    QString filterText() const { return m_filterText; }
    QString sourceFilter() const { return m_sourceFilter; }

    void setFilterText(const QString &text);
    void setSourceFilter(const QString &source);

    void setPackages(QVector<PackageItem> packages);
    void appendPackages(const QVector<PackageItem> &packages);
    void clear();

    Q_INVOKABLE QVariantMap get(int index) const;

signals:
    void countChanged();
    void filterChanged();

private:
    void rebuildFilter();

    static constexpr int kPageSize = 20;

    QVector<PackageItem> m_all;
    QVector<int> m_filtered;
    int m_visibleCount = 0;
    QString m_filterText;
    QString m_sourceFilter = QStringLiteral("all");
};

} // namespace ArchDeck
