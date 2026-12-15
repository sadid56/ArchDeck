#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QVector>

namespace ArchDeck {

struct ErrorLogEntry {
    QString timestamp;
    QString source;
    QString message;
};

class ErrorLogModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    enum Roles {
        TimestampRole = Qt::UserRole + 1,
        SourceRole,
        MessageRole
    };

    explicit ErrorLogModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return m_entries.size(); }

    Q_INVOKABLE void addLog(const QString &source, const QString &message);
    Q_INVOKABLE void clear();

signals:
    void countChanged();

private:
    void save() const;
    QVector<ErrorLogEntry> m_entries;
};

} // namespace ArchDeck
