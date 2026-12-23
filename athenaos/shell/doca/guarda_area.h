#pragma once
// Esvaziar a área de transferência (Configurações › Privacidade e segurança): o que foi copiado some sozinho
// depois do tempo escolhido; senha copiada de um gerenciador de senhas (marcada pelo app) some em 30 segundos.
// Roda dentro do Plasma (a doca já está lá): nenhum programa novo em segundo plano.
#include "ultima_copia.h"
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>
#include <KSystemClipboard>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QMimeData>
#include <QTimer>

class GuardaArea : public QObject
{
public:
    explicit GuardaArea(QObject *pai) : QObject(pai)
    {
        m_relogio.setSingleShot(true);
        connect(&m_relogio, &QTimer::timeout, this, &GuardaArea::esvaziar);
        ler();
        m_cfg = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_cfg.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) {
            if (g.name() == QLatin1String("Seguranca")) ler();
        });
        m_area = KSystemClipboard::instance();
        if (m_area) connect(m_area, &KSystemClipboard::changed, this, &GuardaArea::mudou);
    }

private:
    void ler()
    {
        KSharedConfig::Ptr c = KSharedConfig::openConfig(QStringLiteral("athenarc"));
        c->reparseConfiguration();
        m_minutos = c->group(QStringLiteral("Seguranca")).readEntry("EsvaziarAreaMinutos", 2);   // 0 = nunca
        if (m_minutos <= 0) m_relogio.stop();
    }
    void mudou(QClipboard::Mode modo)
    {
        if (modo != QClipboard::Clipboard || m_esvaziando) return;
        const QMimeData *d = m_area->mimeData(QClipboard::Clipboard);
        if (!d || d->formats().isEmpty()) { m_relogio.stop(); return; }
        const bool senha = d->data(QStringLiteral("x-kde-passwordManagerHint")) == "secret";
        if (senha) m_relogio.start(30 * 1000);
        else if (soArquivos(d)) m_relogio.stop();   // arquivos copiados não são segredo: esperam para ser colados
        else if (m_minutos > 0) m_relogio.start(m_minutos * 60 * 1000);
        else m_relogio.stop();
    }
    static bool soArquivos(const QMimeData *d)
    {
        const QList<QUrl> us = d->urls();
        for (const QUrl &u : us) if (!u.isLocalFile()) return false;
        return !us.isEmpty();
    }
    void esvaziar()
    {
        if (!m_area) return;
        m_esvaziando = true;
        UltimaCopia::esquecer();
        m_area->clear(QClipboard::Clipboard);
        m_esvaziando = false;
        // e a lista do Klipper (o que ficou guardado para colar de novo)
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.klipper"), QStringLiteral("/klipper"),
                                                                          QStringLiteral("org.kde.klipper.klipper"), QStringLiteral("clearClipboardHistory")),
                                           QDBus::NoBlock);
    }

    KSystemClipboard *m_area = nullptr;
    KConfigWatcher::Ptr m_cfg;
    QTimer m_relogio;
    int m_minutos = 2;
    bool m_esvaziando = false;
};
