#pragma once
// Câmera e microfone em uso (Configurações › Privacidade e segurança › Mostrar na barra quando estão em uso).
// Sem nada rodando à parte e sem ficar perguntando de tempos em tempos:
//   microfone: o servidor de som avisa quando um app começa ou para de gravar (PipeWire pela interface do Pulse);
//   câmera: o núcleo avisa (inotify) quando alguém abre ou fecha /dev/video*; aí a barra vê quem está com ela aberta.
// Quem usou fica anotado em ~/.local/share/athena/uso-camera-microfone.json (só o nome do app; as Configurações mostram).
#include <KConfigGroup>
#include "../../apps/comum/hora.h"
#include <KConfigWatcher>
#include <KSharedConfig>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSet>
#include <QTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>
#include <QVariant>
#include <csignal>
#include <cstring>
#include <pulse/context.h>
#include <pulse/introspect.h>
#include <pulse/subscribe.h>
#include <pulse/thread-mainloop.h>
#include <sys/inotify.h>
#include <unistd.h>

class UsoCameraMic : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ligado READ ligado NOTIFY mudou)
    Q_PROPERTY(bool camera READ camera NOTIFY mudou)
    Q_PROPERTY(bool microfone READ microfone NOTIFY mudou)
    Q_PROPERTY(QVariantList usando READ usando NOTIFY mudou)   // [{tipo: "camera"|"microfone", app, desde, id}]
public:
    explicit UsoCameraMic(QObject *pai = nullptr) : QObject(pai)
    {
        lerAjuste();
        m_cfg = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_cfg.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) { if (g.name() == QLatin1String("Seguranca")) { lerAjuste(); Q_EMIT mudou(); } });
        // câmera
        m_ino = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
        if (m_ino >= 0) {
            inotify_add_watch(m_ino, "/dev", IN_CREATE | IN_DELETE);
            vigiarCameras();
            m_notif = new QSocketNotifier(m_ino, QSocketNotifier::Read, this);
            connect(m_notif, &QSocketNotifier::activated, this, [this] {
                char buf[4096];
                bool dev = false;
                while (::read(m_ino, buf, sizeof buf) > 0) dev = true;
                if (dev) vigiarCameras();
                m_atraso.start();   // abre e fecha em rajada: olha uma vez, logo depois
            });
        }
        m_atraso.setSingleShot(true);
        m_atraso.setInterval(400);
        connect(&m_atraso, &QTimer::timeout, this, &UsoCameraMic::verCamera);
        verCamera();
        // microfone
        m_laco = pa_threaded_mainloop_new();
        if (m_laco) {
            m_ctx = pa_context_new(pa_threaded_mainloop_get_api(m_laco), "Athena barra");
            pa_context_set_state_callback(m_ctx, &UsoCameraMic::estadoPulse, this);
            pa_context_connect(m_ctx, nullptr, PA_CONTEXT_NOFAIL, nullptr);
            pa_threaded_mainloop_start(m_laco);
        }
    }
    ~UsoCameraMic() override
    {
        if (m_laco) {
            pa_threaded_mainloop_stop(m_laco);
            if (m_ctx) { pa_context_disconnect(m_ctx); pa_context_unref(m_ctx); }
            pa_threaded_mainloop_free(m_laco);
        }
        if (m_ino >= 0) ::close(m_ino);
    }

    bool ligado() const { return m_ligado; }
    bool camera() const { return m_ligado && !m_cameras.isEmpty(); }
    bool microfone() const { return m_ligado && !m_mics.isEmpty(); }
    QVariantList usando() const
    {
        QVariantList l;
        for (auto it = m_cameras.cbegin(); it != m_cameras.cend(); ++it)
            l << QVariantMap{{QStringLiteral("tipo"), QStringLiteral("camera")}, {QStringLiteral("app"), it.value().first}, {QStringLiteral("desde"), it.value().second}, {QStringLiteral("id"), it.key()}};
        for (auto it = m_mics.cbegin(); it != m_mics.cend(); ++it)
            l << QVariantMap{{QStringLiteral("tipo"), QStringLiteral("microfone")}, {QStringLiteral("app"), it.value().first}, {QStringLiteral("desde"), it.value().second}, {QStringLiteral("id"), it.key()}};
        return l;
    }

    // Parar: o microfone para de chegar ao app (o app continua aberto); a câmera só para fechando o app que a abriu
    Q_INVOKABLE void parar(const QString &tipo, int id)
    {
        if (tipo == QLatin1String("microfone") && m_ctx) {
            pa_threaded_mainloop_lock(m_laco);
            if (pa_operation *o = pa_context_kill_source_output(m_ctx, uint32_t(id), nullptr, nullptr)) pa_operation_unref(o);
            pa_threaded_mainloop_unlock(m_laco);
        } else if (tipo == QLatin1String("camera") && id > 1 && QFileInfo(QStringLiteral("/proc/%1").arg(id)).ownerId() == ::getuid()) {
            ::kill(pid_t(id), SIGTERM);
        }
    }

Q_SIGNALS:
    void mudou();

private:
    void lerAjuste()
    {
        KSharedConfig::Ptr c = KSharedConfig::openConfig(QStringLiteral("athenarc"));
        c->reparseConfiguration();
        m_ligado = c->group(QStringLiteral("Seguranca")).readEntry("IndicadorCameraMic", true);
    }
    void vigiarCameras()
    {
        for (const QString &v : QDir(QStringLiteral("/dev")).entryList({QStringLiteral("video*")}, QDir::System))
            if (!m_vigiados.contains(v)) {
                inotify_add_watch(m_ino, QFile::encodeName(QStringLiteral("/dev/") + v).constData(), IN_OPEN | IN_CLOSE);
                m_vigiados << v;
            }
    }
    static QString nomeDoProcesso(int pid)
    {
        QFile f(QStringLiteral("/proc/%1/comm").arg(pid));
        QString n = f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
        static const QHash<QString, QString> bonitos{{QStringLiteral("firefox-esr"), QStringLiteral("Firefox")}, {QStringLiteral("firefox"), QStringLiteral("Firefox")},
                                                    {QStringLiteral("falkon"), QStringLiteral("Navegador")}, {QStringLiteral("Discord"), QStringLiteral("Discord")},
                                                    {QStringLiteral("discord"), QStringLiteral("Discord")}, {QStringLiteral("athena-gravador"), QStringLiteral("Gravador")},
                                                    {QStringLiteral("QtWebEngineProc"), QStringLiteral("Navegador")}, {QStringLiteral("pipewire"), QStringLiteral("Câmera do sistema")}};
        if (bonitos.contains(n)) return bonitos.value(n);
        return n.isEmpty() ? QStringLiteral("Um app") : n.left(1).toUpper() + n.mid(1);
    }
    // quem está com /dev/video* aberto (só os processos da própria pessoa; o wireplumber só espia os dispositivos)
    void verCamera()
    {
        QHash<int, QPair<QString, QString>> agora;
        for (const QString &p : QDir(QStringLiteral("/proc")).entryList(QDir::Dirs)) {
            bool ok = false;
            const int pid = p.toInt(&ok);
            if (!ok) continue;
            const QString fd = QStringLiteral("/proc/") + p + QStringLiteral("/fd");
            for (const QString &e : QDir(fd).entryList(QDir::System | QDir::NoDotAndDotDot)) {
                if (!QFile::symLinkTarget(fd + QLatin1Char('/') + e).startsWith(QLatin1String("/dev/video"))) continue;
                const QString n = nomeDoProcesso(pid);
                if (n == QLatin1String("Wireplumber")) break;
                agora.insert(pid, {n, m_cameras.contains(pid) ? m_cameras.value(pid).second : QTime::currentTime().toString(Hora::formato())});
                break;
            }
        }
        if (QSet<int>(agora.keyBegin(), agora.keyEnd()) != QSet<int>(m_cameras.keyBegin(), m_cameras.keyEnd())) {
            m_cameras = agora;
            for (const auto &v : std::as_const(agora)) anotar(QStringLiteral("camera"), v.first);
            Q_EMIT mudou();
        }
    }
    // ── servidor de som ──
    static void estadoPulse(pa_context *c, void *eu)
    {
        if (pa_context_get_state(c) != PA_CONTEXT_READY) return;
        pa_context_set_subscribe_callback(c, &UsoCameraMic::eventoPulse, eu);
        if (pa_operation *o = pa_context_subscribe(c, PA_SUBSCRIPTION_MASK_SOURCE_OUTPUT, nullptr, nullptr)) pa_operation_unref(o);
        static_cast<UsoCameraMic *>(eu)->listarMics();
    }
    static void eventoPulse(pa_context *, pa_subscription_event_type_t, uint32_t, void *eu) { static_cast<UsoCameraMic *>(eu)->listarMics(); }
    void listarMics()   // roda na linha do Pulse
    {
        m_novos.clear();
        if (pa_operation *o = pa_context_get_source_output_info_list(m_ctx, &UsoCameraMic::infoMic, this)) pa_operation_unref(o);
    }
    static void infoMic(pa_context *, const pa_source_output_info *i, int fim, void *ptr)
    {
        auto *eu = static_cast<UsoCameraMic *>(ptr);
        if (!fim && i) {
            // o próprio sistema medindo o volume (o medidor das Configurações e da barra) não conta
            const char *app = pa_proplist_gets(i->proplist, PA_PROP_APPLICATION_NAME);
            const char *idApp = pa_proplist_gets(i->proplist, PA_PROP_APPLICATION_ID);
            const char *papel = pa_proplist_gets(i->proplist, PA_PROP_MEDIA_ROLE);
            auto igual = [](const char *a, const char *b) { return a && !strcmp(a, b); };
            const bool medidor = igual(papel, "abstract") || igual(idApp, "org.kde.plasma-pa") || igual(idApp, "org.PulseAudio.pavucontrol")
                              || igual(app, "Athena barra") || igual(app, "plasmashell") || igual(app, "PulseAudio Volume Control") || igual(app, "KDE Power Management System");
            if (!medidor && !i->corked) eu->m_novos.insert(int(i->index), QString::fromUtf8(app ? app : "Um app"));
            return;
        }
        const QHash<int, QString> novos = eu->m_novos;
        QMetaObject::invokeMethod(eu, [eu, novos] {
            QHash<int, QPair<QString, QString>> m;
            for (auto it = novos.cbegin(); it != novos.cend(); ++it)
                m.insert(it.key(), {it.value(), eu->m_mics.contains(it.key()) ? eu->m_mics.value(it.key()).second : QTime::currentTime().toString(Hora::formato())});
            if (QSet<int>(m.keyBegin(), m.keyEnd()) == QSet<int>(eu->m_mics.keyBegin(), eu->m_mics.keyEnd())) return;
            for (const auto &v : std::as_const(m)) eu->anotar(QStringLiteral("microfone"), v.first);
            eu->m_mics = m;
            Q_EMIT eu->mudou();
        }, Qt::QueuedConnection);
    }
    void anotar(const QString &tipo, const QString &app)
    {
        const QString arq = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/uso-camera-microfone.json");
        QFile f(arq);
        QJsonObject o = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
        f.close();
        QJsonArray l = o.value(tipo).toArray();
        for (int i = l.size() - 1; i >= 0; --i)
            if (l.at(i).toString() == app) l.removeAt(i);
        l.prepend(app);
        while (l.size() > 8) l.removeLast();
        o.insert(tipo, l);
        QDir().mkpath(QFileInfo(arq).absolutePath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
    }

    KConfigWatcher::Ptr m_cfg;
    bool m_ligado = true;
    int m_ino = -1;
    QSocketNotifier *m_notif = nullptr;
    QStringList m_vigiados;
    QTimer m_atraso;
    QHash<int, QPair<QString, QString>> m_cameras, m_mics;   // id -> (app, desde)
    QHash<int, QString> m_novos;
    pa_threaded_mainloop *m_laco = nullptr;
    pa_context *m_ctx = nullptr;
};
