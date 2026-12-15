import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

Kirigami.ScrollablePage {
    id: page
    implicitHeight: 0
    title: i18n("Updates (%1)", appController.updatesModel.count)

    Component.onCompleted: {
        appController.checkUpdates()
        appController.fetchArchNews()
        appController.checkSelfUpdate()
    }

    header: ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.mediumSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: Kirigami.Units.largeSpacing
            visible: appController.archNews.length > 0
            type: Kirigami.MessageType.Information
            text: appController.archNews.length > 0
                  ? i18n("Latest Arch News: %1", appController.archNews[0].title)
                  : ""
            actions: [
                Kirigami.Action {
                    text: i18n("Read News")
                    icon.name: "internet-web-browser"
                    onTriggered: {
                        appController.settings.markNewsAsRead(appController.archNews[0].link)
                        Qt.openUrlExternally(appController.archNews[0].link)
                    }
                }
            ]
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: appController.archNews.length > 0 ? Kirigami.Units.smallSpacing : Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            implicitHeight: heroCol.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: 12
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0.0
                    color: appController.updatesModel.count > 0
                           ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.14)
                           : Qt.rgba(Kirigami.Theme.positiveTextColor.r, Kirigami.Theme.positiveTextColor.g, Kirigami.Theme.positiveTextColor.b, 0.10)
                }
                GradientStop { position: 1.0; color: Kirigami.Theme.backgroundColor }
            }
            border.width: 1
            border.color: appController.updatesModel.count > 0
                          ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.35)
                          : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

            ColumnLayout {
                id: heroCol
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: Kirigami.Units.largeSpacing
                }
                spacing: Kirigami.Units.mediumSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    Rectangle {
                        Layout.preferredWidth: 46
                        Layout.preferredHeight: 46
                        radius: 11
                        color: appController.updatesModel.count > 0
                               ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
                               : Qt.rgba(Kirigami.Theme.positiveTextColor.r, Kirigami.Theme.positiveTextColor.g, Kirigami.Theme.positiveTextColor.b, 0.16)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: appController.updatesModel.count > 0 ? "system-software-update" : "checkmark"
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            width: 26
                            height: 26
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Kirigami.Heading {
                            level: 3
                            text: appController.updatesModel.count > 0
                                  ? i18n("%1 Update(s) Ready", appController.updatesModel.count)
                                  : i18n("Everything is Up to Date")
                        }
                        Controls.Label {
                            text: appController.updatesModel.count > 0
                                  ? i18n("Review and apply pending updates across your configured package sources.")
                                  : i18n("All Pacman, AUR, Flatpak, and firmware packages are at their latest versions.")
                            opacity: 0.72
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }

                    Controls.Button {
                        text: i18n("Check")
                        icon.name: "view-refresh"
                        enabled: !appController.busy
                        onClicked: appController.checkUpdates()
                    }

                    Controls.Button {
                        text: i18n("Upgrade System")
                        icon.name: "system-software-update"
                        highlighted: appController.updatesModel.count > 0
                        enabled: !appController.shellRunner.running && appController.updatesModel.count > 0
                        onClicked: appController.updateSource("pacman", "", "")
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    visible: appController.updateStatus.length > 0

                    Repeater {
                        model: appController.updateStatus
                        delegate: Rectangle {
                            required property string modelData
                            radius: 6
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                            border.width: 1
                            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                            implicitWidth: statusLbl.implicitWidth + 16
                            implicitHeight: statusLbl.implicitHeight + 8

                            Controls.Label {
                                id: statusLbl
                                anchors.centerIn: parent
                                text: modelData
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                opacity: 0.85
                            }
                        }
                    }
                }
            }
        }
    }

    actions: [
        Kirigami.Action {
            text: i18n("Check Updates")
            icon.name: "view-refresh"
            onTriggered: appController.checkUpdates()
        }
    ]

    ListView {
        id: listView
        model: appController.updatesModel
        spacing: Kirigami.Units.smallSpacing
        topMargin: Kirigami.Units.smallSpacing
        bottomMargin: Kirigami.Units.largeSpacing * 2
        reuseItems: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            visible: listView.count === 0 && !appController.busy
            icon.name: "checkmark"
            text: i18n("No pending updates")
            explanation: i18n("Your system is completely up to date.")
        }

        Controls.BusyIndicator {
            anchors.centerIn: parent
            running: appController.busy
            visible: running
        }

        delegate: Item {
            id: delegateRoot
            required property var model
            required property int index
            width: listView.width
            height: rowCard.implicitHeight

            Rectangle {
                id: rowCard
                anchors {
                    left: parent.left
                    right: parent.right
                    leftMargin: Kirigami.Units.largeSpacing
                    rightMargin: Kirigami.Units.largeSpacing
                }
                implicitHeight: rowLayout.implicitHeight + Kirigami.Units.largeSpacing * 1.5
                radius: 10
                color: cardHover.hovered
                       ? Qt.rgba(Kirigami.Theme.alternateBackgroundColor.r, Kirigami.Theme.alternateBackgroundColor.g, Kirigami.Theme.alternateBackgroundColor.b, 0.85)
                       : Qt.rgba(Kirigami.Theme.alternateBackgroundColor.r, Kirigami.Theme.alternateBackgroundColor.g, Kirigami.Theme.alternateBackgroundColor.b, 0.50)
                border.width: 1
                border.color: cardHover.hovered
                              ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55)
                              : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

                Behavior on border.color { ColorAnimation { duration: 120 } }
                Behavior on color { ColorAnimation { duration: 120 } }
                HoverHandler { id: cardHover }

                RowLayout {
                    id: rowLayout
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: Kirigami.Units.largeSpacing
                        rightMargin: Kirigami.Units.largeSpacing
                    }
                    spacing: Kirigami.Units.largeSpacing

                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        radius: 8
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: delegateRoot.model.iconName || "package-x-generic"
                            fallback: "package-x-generic"
                            width: 24
                            height: 24
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            Controls.Label {
                                text: delegateRoot.model.name
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16)
                                border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.35)
                                border.width: 1
                                radius: 5
                                implicitWidth: srcLbl.implicitWidth + 10
                                implicitHeight: srcLbl.implicitHeight + 4
                                Controls.Label {
                                    id: srcLbl
                                    anchors.centerIn: parent
                                    text: delegateRoot.model.source.toUpperCase()
                                    color: Kirigami.Theme.highlightColor
                                    font.pointSize: Kirigami.Theme.smallFont.pointSize - 1
                                    font.bold: true
                                }
                            }
                        }
                        Controls.Label {
                            text: delegateRoot.model.description || delegateRoot.model.repository
                            opacity: 0.7
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    RowLayout {
                        spacing: 6
                        Controls.Label {
                            text: delegateRoot.model.version
                            opacity: 0.55
                            font.family: "monospace"
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            visible: Boolean(delegateRoot.model.newVersion)
                        }
                        Controls.Label {
                            text: "→"
                            opacity: 0.5
                            visible: Boolean(delegateRoot.model.newVersion)
                        }
                        Rectangle {
                            radius: 6
                            color: Qt.rgba(Kirigami.Theme.positiveTextColor.r, Kirigami.Theme.positiveTextColor.g, Kirigami.Theme.positiveTextColor.b, 0.14)
                            implicitWidth: newVerLbl.implicitWidth + 12
                            implicitHeight: newVerLbl.implicitHeight + 6
                            Controls.Label {
                                id: newVerLbl
                                anchors.centerIn: parent
                                text: delegateRoot.model.newVersion || delegateRoot.model.version
                                color: Kirigami.Theme.positiveTextColor
                                font.family: "monospace"
                                font.bold: true
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }
                        }
                    }

                    Controls.Button {
                        text: delegateRoot.model.source === "pacman" ? i18n("Review") : i18n("Update")
                        icon.name: "system-software-update"
                        enabled: !appController.shellRunner.running
                        onClicked: appController.updateSource(delegateRoot.model.source, delegateRoot.model.pkgId, delegateRoot.model.installation)
                    }
                }
            }
        }
    }
}
