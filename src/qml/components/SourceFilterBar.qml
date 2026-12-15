import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: bar
    property string selectedSource: "all"
    property var sources: [
        { id: "all", label: i18n("All") },
        { id: "pacman", label: i18n("Pacman") },
        { id: "foreign", label: i18n("Foreign") },
        { id: "tarball", label: i18n("Tarball") },
        { id: "aur", label: i18n("AUR") },
        { id: "flatpak", label: i18n("Flatpak") },
        { id: "snap", label: i18n("Snap") },
        { id: "appimage", label: i18n("AppImage") }
    ]

    spacing: Kirigami.Units.smallSpacing

    Repeater {
        model: bar.sources
        delegate: Controls.Button {
            required property var modelData
            text: modelData.label
            checkable: true
            checked: bar.selectedSource === modelData.id
            onClicked: bar.selectedSource = modelData.id
        }
    }
}
