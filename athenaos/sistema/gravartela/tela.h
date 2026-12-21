#pragma once
// A tela inteira como uma fonte do PipeWire, pedida ao KWin pelo protocolo zkde_screencast_unstable_v1 (o mesmo do
// Spectacle), com o ponteiro do mouse desenhado na imagem. Conexão Wayland própria (C puro), lida pelo laço do Qt.
#include <QObject>
#include <QSocketNotifier>
#include <cstring>
#include <wayland-client.h>
#include "zkde-screencast-unstable-v1-client-protocol.h"

class Tela : public QObject
{
    Q_OBJECT
public:
    explicit Tela(QObject *pai = nullptr) : QObject(pai) {}
    ~Tela() override
    {
        if (m_fluxo) zkde_screencast_stream_unstable_v1_close(m_fluxo);
        if (m_tela) wl_display_flush(m_tela), wl_display_disconnect(m_tela);
    }
    // pede o fluxo; responde com pronto(no) ou falhou(motivo)
    bool pedir()
    {
        m_tela = wl_display_connect(nullptr);
        if (!m_tela) { Q_EMIT falhou(QStringLiteral("sem Wayland")); return false; }
        auto *reg = wl_display_get_registry(m_tela);
        wl_registry_add_listener(reg, &s_registro, this);
        wl_display_roundtrip(m_tela);
        if (!m_cast) { Q_EMIT falhou(QStringLiteral("o KWin não liberou a gravação da tela para este programa")); return false; }
        if (!m_saida) { Q_EMIT falhou(QStringLiteral("nenhuma tela")); return false; }
        m_fluxo = zkde_screencast_unstable_v1_stream_output(m_cast, m_saida, ZKDE_SCREENCAST_UNSTABLE_V1_POINTER_EMBEDDED);
        zkde_screencast_stream_unstable_v1_add_listener(m_fluxo, &s_fluxo, this);
        wl_display_flush(m_tela);
        auto *n = new QSocketNotifier(wl_display_get_fd(m_tela), QSocketNotifier::Read, this);
        connect(n, &QSocketNotifier::activated, this, [this] {
            if (wl_display_dispatch(m_tela) < 0) Q_EMIT falhou(QStringLiteral("a conexão com o KWin caiu"));
        });
        return true;
    }
Q_SIGNALS:
    void pronto(quint32 no);
    void falhou(const QString &motivo);
    void fechou();

private:
    static void global(void *d, wl_registry *r, uint32_t nome, const char *iface, uint32_t ver)
    {
        auto *t = static_cast<Tela *>(d);
        if (!strcmp(iface, zkde_screencast_unstable_v1_interface.name))
            t->m_cast = static_cast<zkde_screencast_unstable_v1 *>(wl_registry_bind(r, nome, &zkde_screencast_unstable_v1_interface, ver < 4 ? ver : 4));
        else if (!strcmp(iface, wl_output_interface.name) && !t->m_saida)   // a primeira tela (a principal)
            t->m_saida = static_cast<wl_output *>(wl_registry_bind(r, nome, &wl_output_interface, 1));
    }
    static void globalSaiu(void *, wl_registry *, uint32_t) {}
    static void fechado(void *d, zkde_screencast_stream_unstable_v1 *) { Q_EMIT static_cast<Tela *>(d)->fechou(); }
    static void criado(void *d, zkde_screencast_stream_unstable_v1 *, uint32_t no) { Q_EMIT static_cast<Tela *>(d)->pronto(no); }
    static void erro(void *d, zkde_screencast_stream_unstable_v1 *, const char *m) { Q_EMIT static_cast<Tela *>(d)->falhou(QString::fromUtf8(m)); }
    static constexpr wl_registry_listener s_registro = {global, globalSaiu};
    static constexpr zkde_screencast_stream_unstable_v1_listener s_fluxo = {fechado, criado, erro};

    wl_display *m_tela = nullptr;
    zkde_screencast_unstable_v1 *m_cast = nullptr;
    wl_output *m_saida = nullptr;
    zkde_screencast_stream_unstable_v1 *m_fluxo = nullptr;
};
