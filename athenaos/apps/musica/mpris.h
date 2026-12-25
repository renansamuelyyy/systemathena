#pragma once
// MPRIS: o que a Central, a tela de bloqueio, a doca e as teclas de mídia usam para ver e mandar no tocador
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QUrl>
#include "capas.h"
#include "tocador.h"

class MprisRaiz : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ sim) Q_PROPERTY(bool CanRaise READ sim) Q_PROPERTY(bool HasTrackList READ nao)
    Q_PROPERTY(QString Identity READ nome) Q_PROPERTY(QString DesktopEntry READ entrada)
    Q_PROPERTY(QStringList SupportedUriSchemes READ esquemas) Q_PROPERTY(QStringList SupportedMimeTypes READ tipos)
public:
    explicit MprisRaiz(Tocador *t) : QDBusAbstractAdaptor(t), m_t(t) {}
    bool sim() const { return true; } bool nao() const { return false; }
    QString nome() const { return QStringLiteral("Música"); } QString entrada() const { return QStringLiteral("athena-musica"); }
    QStringList esquemas() const { return {QStringLiteral("file")}; } QStringList tipos() const { return {QStringLiteral("audio/mpeg"), QStringLiteral("audio/flac"), QStringLiteral("audio/ogg"), QStringLiteral("audio/mp4")}; }
public Q_SLOTS:
    void Raise() { Q_EMIT m_t->mostrar(); }
    void Quit() { Q_EMIT m_t->sair(); }
private:
    Tocador *m_t;
};

class MprisTocador : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ estado) Q_PROPERTY(QString LoopStatus READ repete WRITE setRepete) Q_PROPERTY(double Rate READ um WRITE setUm) Q_PROPERTY(bool Shuffle READ mistura WRITE setMistura)
    Q_PROPERTY(QVariantMap Metadata READ dados) Q_PROPERTY(double Volume READ volume WRITE setVolume) Q_PROPERTY(qlonglong Position READ posicao) Q_PROPERTY(double MinimumRate READ um) Q_PROPERTY(double MaximumRate READ um)
    Q_PROPERTY(bool CanGoNext READ temProxima) Q_PROPERTY(bool CanGoPrevious READ temAlgo) Q_PROPERTY(bool CanPlay READ temAlgo) Q_PROPERTY(bool CanPause READ temAlgo) Q_PROPERTY(bool CanSeek READ temAlgo) Q_PROPERTY(bool CanControl READ sim)
public:
    explicit MprisTocador(Tocador *t) : QDBusAbstractAdaptor(t), m_t(t)
    {
        connect(t, &Tocador::tocandoMudou, this, [this] { avisar({{QStringLiteral("PlaybackStatus"), estado()}}); });
        connect(t, &Tocador::atualMudou, this, [this] { avisar({{QStringLiteral("Metadata"), dados()}, {QStringLiteral("CanPlay"), temAlgo()}, {QStringLiteral("CanPause"), temAlgo()}, {QStringLiteral("CanSeek"), temAlgo()}, {QStringLiteral("CanGoPrevious"), temAlgo()}, {QStringLiteral("PlaybackStatus"), estado()}}); });
        connect(t, &Tocador::filaMudou, this, [this] { avisar({{QStringLiteral("CanGoNext"), temProxima()}}); });
        connect(t, &Tocador::modoMudou, this, [this] { avisar({{QStringLiteral("LoopStatus"), repete()}, {QStringLiteral("Shuffle"), mistura()}}); });
        connect(t, &Tocador::volumeMudou, this, [this] { avisar({{QStringLiteral("Volume"), volume()}}); });
        connect(t, &Tocador::pulou, this, [this] { Q_EMIT Seeked(posicao()); });
    }
    QString estado() const { return m_t->atual() < 0 ? QStringLiteral("Stopped") : m_t->tocando() ? QStringLiteral("Playing") : QStringLiteral("Paused"); }
    QString repete() const { return m_t->repetir() == 2 ? QStringLiteral("Track") : m_t->repetir() == 1 ? QStringLiteral("Playlist") : QStringLiteral("None"); }
    void setRepete(const QString &r) { m_t->setRepetir(r == QLatin1String("Track") ? 2 : r == QLatin1String("Playlist") ? 1 : 0); }
    double um() const { return 1; } void setUm(double) {} bool sim() const { return true; }
    bool mistura() const { return m_t->misturar(); } void setMistura(bool m) { m_t->setMisturar(m); }
    double volume() const { return m_t->mudo() ? 0 : m_t->volume() / 100.; } void setVolume(double v) { m_t->setVolume(qRound(v * 100)); }
    qlonglong posicao() const { return qlonglong(m_t->posicao() * 1e6); }
    bool temAlgo() const { return m_t->atual() >= 0; } bool temProxima() const { return m_t->temProxima(); }
    QVariantMap dados() const
    {
        const QVariantMap f = m_t->faixa(); if (f.isEmpty()) return {{QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(QStringLiteral("/org/mpris/MediaPlayer2/TrackList/NoTrack")))}};
        QVariantMap m{{QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(QStringLiteral("/org/athena/musica/%1").arg(m_t->atual())))}, {QStringLiteral("mpris:length"), qlonglong(m_t->duracao() * 1e6)}, {QStringLiteral("xesam:title"), f[QStringLiteral("titulo")]}, {QStringLiteral("xesam:artist"), QStringList{f[QStringLiteral("artista")].toString()}}, {QStringLiteral("xesam:album"), f[QStringLiteral("album")]}, {QStringLiteral("xesam:url"), QUrl::fromLocalFile(f[QStringLiteral("caminho")].toString()).toString()}};
        if (const QString c = Capas::arquivo(f[QStringLiteral("capa")].toString()); !c.isEmpty()) m[QStringLiteral("mpris:artUrl")] = QUrl::fromLocalFile(c).toString();
        return m;
    }
public Q_SLOTS:
    void Next() { m_t->proxima(); } void Previous() { m_t->anterior(); } void Pause() { m_t->pausar(); } void PlayPause() { m_t->tocarOuPausar(); } void Stop() { m_t->pausar(); m_t->buscar(0); } void Play() { m_t->tocarAgora(); }
    void Seek(qlonglong d) { m_t->buscar(m_t->posicao() + d / 1e6); }
    void SetPosition(const QDBusObjectPath &p, qlonglong s) { if (p.path() == QStringLiteral("/org/athena/musica/%1").arg(m_t->atual())) m_t->buscar(s / 1e6); }
    void OpenUri(const QString &u) { m_t->tocarArquivos({QUrl(u).toLocalFile()}); }
Q_SIGNALS:
    void Seeked(qlonglong Position);
private:
    void avisar(const QVariantMap &m) { auto s = QDBusMessage::createSignal(QStringLiteral("/org/mpris/MediaPlayer2"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged")); s << QStringLiteral("org.mpris.MediaPlayer2.Player") << m << QStringList(); QDBusConnection::sessionBus().send(s); }
    Tocador *m_t;
};
