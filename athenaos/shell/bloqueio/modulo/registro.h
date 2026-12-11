#pragma once
#include <QObject>
#include <QPointer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <KConfigWatcher>
#include <KSharedConfig>

// Histórico dos avisos (o app Mensagens lê). Quem recebe os avisos do sistema é a área de trabalho
// (plasmashell é o servidor de notificações): cada aviso que chega é classificado (app, site do navegador ou
// app do celular via KDE Connect) e acrescentado em ~/.local/share/athena/avisos.jsonl — uma linha por aviso,
// sem processo a mais. As escolhas por app (silenciar, pausar, mostrar na tela de descanso) ficam em
// athena-avisosrc, gravadas pelo Mensagens; a barra e a tela de bloqueio consultam aqui.
class Registro : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    explicit Registro(QObject *pai = nullptr);

    // {cat: "app"|"site"|"celular", chave, nome, icone, titulo, texto, dispositivo}
    Q_INVOKABLE QVariantMap classificar(const QVariantMap &aviso) const;
    Q_INVOKABLE void registrar(const QVariantMap &aviso);
    // o app está calado agora (desligado ou pausado no Mensagens)?
    Q_INVOKABLE bool calado(const QString &chave) const;
    Q_INVOKABLE bool naTelaDeDescanso(const QString &chave) const;
    // com várias telas, cada área de trabalho carrega o mesmo QML: só a primeira registra (sem avisos repetidos)
    Q_INVOKABLE bool reservar(QObject *quem);

    static QString caminhoHistorico();

private:
    QVariantMap escolhas(const QString &chave) const;
    KSharedConfig::Ptr m_cfg;
    KConfigWatcher::Ptr m_vigia;
    QVariantMap m_apps;
    QPointer<QObject> m_dono;
    qint64 m_ultimo = 0;
    int m_seq = 0;
};
