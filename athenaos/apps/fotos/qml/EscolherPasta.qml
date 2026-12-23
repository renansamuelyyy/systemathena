import QtQuick
import QtQuick.Dialogs

// Janela do sistema para escolher uma pasta (só entra na memória quando é pedida)
FolderDialog {
    signal escolheu(url pasta)
    onAccepted: escolheu(selectedFolder)
}
