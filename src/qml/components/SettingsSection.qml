import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: root
    property string title: ""
    default property alias content: innerColumn.data

    Layout.fillWidth: true
    spacing: Kirigami.Units.smallSpacing

    Kirigami.ListSectionHeader {
        Layout.fillWidth: true
        text: root.title
        visible: root.title.length > 0
        leftPadding: 0
        rightPadding: 0
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: innerColumn.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: 8
        Kirigami.Theme.colorSet: Kirigami.Theme.View
        color: Kirigami.Theme.backgroundColor
        border.width: 1
        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

        ColumnLayout {
            id: innerColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: Kirigami.Units.largeSpacing
            }
            spacing: Kirigami.Units.mediumSpacing
        }
    }
}
