import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.Page {
    id: page
    title: i18n("Local Installer")

    FileDialog {
        id: fileDialog
        title: i18n("Select Arch Package, AppImage, Plasmoid, or Tarball")
        nameFilters: [
            i18n("Supported Packages (*.pkg.tar.zst *.pkg.tar.xz *.pkg.tar.gz *.AppImage *.appimage *.plasmoid *.tar.gz *.tar.xz *.tar.zst *.tgz)"),
            i18n("All Files (*)")
        ]
        onAccepted: appController.installLocalFile(selectedFile)
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 2
        radius: 12
        color: Kirigami.Theme.alternateBackgroundColor
        border.color: dropArea.containsDrag ? Kirigami.Theme.highlightColor : Kirigami.Theme.separatorColor
        border.width: dropArea.containsDrag ? 2 : 1

        DropArea {
            id: dropArea
            anchors.fill: parent
            onDropped: function(drop) {
                if (drop.hasUrls && drop.urls.length > 0) {
                    appController.installLocalFile(drop.urls[0])
                }
            }
        }

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.largeSpacing * 4
            icon.name: "document-open"
            text: i18n("Drop a .pkg.tar.zst, AppImage, .plasmoid, or Tarball here")
            explanation: i18n(".pkg.tar.zst installs via pacman -U (Polkit). AppImages integrate into ~/Applications. Tarballs extract to ~/.local/opt.")
            helpfulAction: Kirigami.Action {
                text: i18n("Browse File...")
                icon.name: "folder-open"
                onTriggered: fileDialog.open()
            }
        }
    }
}
