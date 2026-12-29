import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_cidade: cidade.text
    Kirigami.FormLayout {
        QQC2.TextField { id: cidade; Kirigami.FormData.label: "Cidade:"; placeholderText: "Ex.: Recife" }
        QQC2.Label { text: "A previsão vem do Open-Meteo (gratuito, sem conta). Só o nome da cidade é enviado."; wrapMode: Text.Wrap; Layout.maximumWidth: 360; opacity: 0.7 }
    }
}
