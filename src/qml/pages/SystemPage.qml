import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: i18n("System")
    property var tools: appController.systemTools
    function inspect() { tools.inspect(topic.currentText, target.text.trim(), scope.checked) }
    property string pendingAction
    property string pendingTarget
    property bool pendingUser
    property string pendingUrl
    property bool service
    function confirm(action, isService) {
        if (action === "Edit pacman configuration") {
            configText.text = tools.loadConfig()
            if (configText.text.length) configDialog.open()
            return
        }
        pendingAction = action
        pendingTarget = target.text.trim()
        pendingUser = scope.checked
        pendingUrl = remoteUrl.text.trimmed()
        service = isService
        confirmDialog.open()
    }
    Controls.Dialog {
        id: configDialog
        modal: true
        title: i18n("Edit /etc/pacman.conf")
        width: Math.min(page.width - 24, 760)
        height: Math.min(page.height - 24, 580)
        standardButtons: Controls.Dialog.Save | Controls.Dialog.Cancel
        contentItem: Controls.ScrollView {
            Controls.TextArea {
                id: configText
                font.family: "monospace"
                textFormat: TextEdit.PlainText
                selectByMouse: true
            }
        }
        onAccepted: tools.saveConfig(configText.text)
    }
    Controls.Dialog {
        id: confirmDialog
        modal: true
        title: page.pendingAction
        standardButtons: Controls.Dialog.Ok | Controls.Dialog.Cancel
        contentItem: Controls.Label {
            text: page.service ? i18n("%1 %2 (%3)", page.pendingAction, page.pendingTarget, page.pendingUser ? "user" : "system")
                               : i18n("Continue with %1? %2", page.pendingAction, page.pendingTarget)
                                 + (page.pendingAction.endsWith("Flatpak remote") ? " (" + (page.pendingUser ? "user" : "system") + ") " + page.pendingUrl : "")
        }
        onAccepted: {
            if (page.pendingAction === "Add Flatpak remote" || page.pendingAction === "Remove Flatpak remote")
                tools.flatpakRemote(page.pendingAction === "Add Flatpak remote", page.pendingTarget, page.pendingUrl, page.pendingUser)
            else if (page.service) tools.serviceAction(page.pendingAction, page.pendingTarget, page.pendingUser)
            else tools.manage(page.pendingAction, page.pendingTarget)
        }
    }
    ColumnLayout {
        RowLayout {
            Controls.ComboBox {
                id: topic
                model: ["Failed units", "Services", "Unit status", "Journal", "Disks and mounts", "Kernel", "Drivers",
                        "Firmware devices", "Network", "Bluetooth", "Pacman configuration", "Cached packages", "Snapshots", "Flatpak remotes",
                        "Flatpak permissions", "Snap refreshes", "Package history"]
                onActivated: page.inspect()
            }
            Controls.CheckBox { id: scope; text: i18n("User scope"); onToggled: page.inspect() }
            Controls.Button { text: i18n("Inspect"); onClicked: page.inspect() }
        }
        Controls.TextField { id: target; Layout.fillWidth: true; placeholderText: topic.currentText === "Flatpak remotes" ? i18n("Remote name") : i18n("Unit, package, or snapshot range"); onAccepted: page.inspect() }
        RowLayout {
            visible: topic.currentText === "Flatpak remotes"
            Controls.TextField { id: remoteUrl; placeholderText: i18n("HTTPS repository URL"); Layout.fillWidth: true }
            Controls.Button { text: i18n("Add remote…"); enabled: !appController.shellRunner.running; onClicked: page.confirm("Add Flatpak remote", false) }
            Controls.Button { text: i18n("Remove remote…"); enabled: !appController.shellRunner.running; onClicked: page.confirm("Remove Flatpak remote", false) }
        }
        Controls.TextArea {
            Layout.fillWidth: true
            text: tools.report
            textFormat: TextEdit.PlainText
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            font.family: "monospace"
        }
        RowLayout {
            Controls.ComboBox { id: serviceAction; model: ["start", "stop", "restart", "enable", "disable"] }
            Controls.Button { text: i18n("Apply to unit…"); enabled: target.text.length > 0 && !appController.shellRunner.running; onClicked: page.confirm(serviceAction.currentText, true) }
        }
        RowLayout {
            Controls.ComboBox { id: admin; model: ["Review config merges", "Edit pacman configuration", "Mark package explicit",
                "Mark package as dependency", "Create snapshot", "View snapshot changes", "Open recovery manager", "Refresh snaps", "Manage Flatpak permissions", "Open partition manager"] }
            Controls.Button { text: i18n("Open…"); enabled: !appController.shellRunner.running; onClicked: page.confirm(admin.currentText, false) }
        }
        RowLayout {
            Controls.ComboBox { id: plasma; model: ["Displays", "Audio", "Power", "Appearance", "Shortcuts", "Autostart", "Window rules", "Network connections", "Bluetooth"] }
            Controls.Button {
                text: i18n("Open Plasma settings")
                enabled: !appController.shellRunner.running
                onClicked: tools.openSettings(["kcm_kscreen", "kcm_pulseaudio", "kcm_powerdevilprofilesconfig", "kcm_lookandfeel", "kcm_keys", "kcm_autostart", "kcm_kwinrules", "kcm_networkmanagement", "kcm_bluetooth"][plasma.currentIndex])
            }
        }
    }
    Component.onCompleted: inspect()
}
