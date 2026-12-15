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
        { id: "appimage", label: i18n("AppImage") }
    ]

    spacing: Kirigami.Units.smallSpacing

    Controls.ComboBox {
        id: sourceCombo
        Layout.fillHeight: true
        model: bar.sources
        textRole: "label"
        valueRole: "id"
        implicitWidth: Math.max(130, implicitContentWidth + leftPadding + rightPadding + indicator.width + Kirigami.Units.largeSpacing)
        currentIndex: {
            const idx = bar.sources.findIndex(s => s.id === bar.selectedSource)
            return idx >= 0 ? idx : 0
        }
        onActivated: bar.selectedSource = bar.sources[currentIndex].id
    }
}
