#pragma once
// Gravar e ouvir voz na nota. O som é o do Gravador (a mesma biblioteca, carregada só quando precisa).
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QLibrary>
#include <QObject>
#include <QStandardPaths>
#include <QTimer>
#include "../gravador/midia.h"

class Voz : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool gravando READ gravando NOTIFY mudou)
    Q_PROPERTY(double tempo READ tempo NOTIFY mudou)              // segundos gravados
    Q_PROPERTY(double nivel MEMBER m_nivel NOTIFY mudou)
    Q_PROPERTY(QString arquivo READ arquivo NOTIFY mudou)         // o anexo que está tocando
    Q_PROPERTY(bool tocando READ tocando NOTIFY mudou)
    Q_PROPERTY(double posicao READ posicao NOTIFY mudou)
    Q_PROPERTY(double duracao READ duracao NOTIFY mudou)
public:
    explicit Voz(QObject *pai = nullptr) : QObject(pai) { m_t.setInterval(100); connect(&m_t, &QTimer::timeout, this, &Voz::mudou); }
    bool gravando() const { return m_gravando; }
    double tempo() const { return m_gravando ? m_r.elapsed() / 1000. : 0; }
    QString arquivo() const { return m_arquivo; }
    bool tocando() const { return m_m && m_m->tocando(); }
    double posicao() const { return m_m ? m_m->posicao() / 1000 : 0; }
    double duracao() const { return m_m ? m_m->duracao() / 1000 : 0; }
    Q_INVOKABLE void gravar()
    {
        if (m_gravando || !carregar()) return;
        if (!m_m->temMicrofone()) { Q_EMIT aviso(QStringLiteral("Nenhum microfone ligado a este computador")); return; }
        parar(); m_grava = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-voz-") + QString::number(QDateTime::currentMSecsSinceEpoch()) + m_m->extensao();
        if (!m_m->gravar(m_grava)) { Q_EMIT aviso(QStringLiteral("O microfone não respondeu")); return; }
        m_gravando = true; m_ouviu = false; m_r.start(); m_t.start(); Q_EMIT mudou();
    }
    Q_INVOKABLE void terminar(bool usar) { if (!m_gravando) return; m_usar = usar; m_segundos = tempo(); m_gravando = false; m_t.stop(); m_m->pararGravacao(); Q_EMIT mudou(); }
    Q_INVOKABLE void tocar(const QString &nome, const QString &caminho) { if (!carregar()) return; if (nome != m_arquivo) { m_arquivo = nome; m_m->setFonte(caminho); } m_m->tocarOuPausar(); Q_EMIT mudou(); }
    Q_INVOKABLE void buscar(double s) { if (m_m) m_m->buscar(s * 1000); }
    Q_INVOKABLE void parar() { if (m_m && !m_arquivo.isEmpty()) { m_m->parar(); m_m->setFonte({}); } m_arquivo.clear(); Q_EMIT mudou(); }
Q_SIGNALS:
    void mudou();
    void aviso(const QString &t);
    void gravou(const QString &caminho, const QString &duracao);
private Q_SLOTS:
    void doMidia() { Q_EMIT mudou(); }
    void chegouNivel(float v) { if (m_gravando && !m_ouviu) { m_ouviu = true; m_r.restart(); } m_nivel = double(v); Q_EMIT mudou(); }
    void terminou(const QString &c)
    {
        const int s = qMax(1, qRound(m_segundos)); if (m_usar) Q_EMIT gravou(c, QStringLiteral("%1:%2").arg(s / 60).arg(s % 60, 2, 10, QLatin1Char('0'))); else QFile::remove(c);
    }
    void deuErro(const QString &e) { if (m_gravando) { m_gravando = false; m_t.stop(); } Q_EMIT aviso(QStringLiteral("Não consegui usar o som: ") + e); Q_EMIT mudou(); }
private:
    bool carregar()
    {
        if (m_m) return true;
        QLibrary l(QStringLiteral(ATHENA_LIB) + QStringLiteral("/libathena-gravador-midia")); auto criar = reinterpret_cast<CriarMidiaGravador>(l.resolve(ATHENA_GRAVADOR_MIDIA));
        if (!criar) { Q_EMIT aviso(QStringLiteral("Falta a parte de som do Gravador")); return false; }
        m_m = criar(this); QObject *o = m_m->objeto();
        connect(o, SIGNAL(reproducaoMudou()), this, SLOT(doMidia())); connect(o, SIGNAL(nivel(float)), this, SLOT(chegouNivel(float))); connect(o, SIGNAL(gravacaoTerminou(QString)), this, SLOT(terminou(QString))); connect(o, SIGNAL(erro(QString)), this, SLOT(deuErro(QString)));
        return true;
    }
    MidiaGravador *m_m = nullptr; bool m_gravando = false, m_usar = false, m_ouviu = false; double m_nivel = 0, m_segundos = 0; QString m_arquivo, m_grava; QElapsedTimer m_r; QTimer m_t;
};
