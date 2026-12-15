#include "ErrorLogModel.h"
#include <QSettings>
#include <QVariantMap>

namespace ArchDeck {

ErrorLogModel::ErrorLogModel(QObject *parent)
    : QAbstractListModel(parent) {
    QSettings settings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck"));
    for (const auto &value : settings.value(QStringLiteral("history")).toList()) {
        const auto row = value.toMap();
        m_entries.append({row.value("time").toString(), row.value("source").toString(), row.value("message").toString()});
    }
}

void ErrorLogModel::save() const {
    QVariantList rows;
    for (const auto &entry : m_entries)
        rows.append(QVariantMap{{"time", entry.timestamp}, {"source", entry.source}, {"message", entry.message}});
    QSettings(QStringLiteral("ArchDeck"), QStringLiteral("ArchDeck")).setValue(QStringLiteral("history"), rows);
}

int ErrorLogModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_entries.size();
}

QVariant ErrorLogModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_entries.size()) {
        return {};
    }
    const auto &entry = m_entries[index.row()];
    switch (role) {
    case TimestampRole: return entry.timestamp;
    case SourceRole: return entry.source;
    case MessageRole: return entry.message;
    default: return {};
    }
}

QHash<int, QByteArray> ErrorLogModel::roleNames() const {
    return {
        {TimestampRole, "timestamp"},
        {SourceRole, "source"},
        {MessageRole, "message"}
    };
}

void ErrorLogModel::addLog(const QString &source, const QString &message) {
    constexpr int maxEntries = 200;
    if (m_entries.size() >= maxEntries) {
        beginRemoveRows(QModelIndex(), maxEntries - 1, m_entries.size() - 1);
        m_entries.resize(maxEntries - 1);
        endRemoveRows();
    }
    beginInsertRows(QModelIndex(), 0, 0);
    m_entries.prepend({
        QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss")),
        source,
        message
    });
    endInsertRows();
    save();
    emit countChanged();
}

void ErrorLogModel::clear() {
    beginResetModel();
    m_entries.clear();
    endResetModel();
    save();
    emit countChanged();
}

} // namespace ArchDeck
