// athena-gravar-tela: Meta+Shift+R grava a tela inteira com o som do computador (desenho "O que faltava",
// pranchas 4 a 6). Só existe enquanto grava: a barra mostra o ponto vermelho com o tempo e o menu (Parar e salvar,
// Pausar, Com microfone, Cancelar sem salvar) e fala com este programa pelo D-Bus (org.athena.GravarTela).
// Apertar Meta+Shift+R de novo para e salva. O vídeo vai para Vídeos ("Gravação de tela 21-12 14h02.mp4").
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QtConcurrent>
#include <csignal>
#include <functional>
#include <memory>
#include "pipewirerecord.h"
#include "juntar.h"
#include "tela.h"
#include "sair.h"

static void avisarBarra(const QString &tipo, const QString &texto)
{
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"),
                                            QStringLiteral("org.athena.Barra"), QStringLiteral("Indicador"));
    m.setArguments({tipo, texto});
    QDBusConnection::sessionBus().call(m, QDBus::NoBlock);
}

class Gravacao : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.GravarTela")
public:
    Gravacao()
    {
        m_pasta = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)
                  + QStringLiteral("/athena/gravacao-%1").arg(QCoreApplication::applicationPid());
        QDir().mkpath(m_pasta);
        connect(&m_tela, &Tela::pronto, this, [this](quint32 no) {
            m_no = no;
            comecarTrecho();
            avisarBarra(QStringLiteral("gravando"), QString());
            depoisDeFechar();   // "parar" pedido antes de a tela chegar
        });
        connect(&m_tela, &Tela::falhou, this, [this](const QString &m) { erro(QStringLiteral("Não deu para gravar a tela: ") + m); });
        connect(&m_tela, &Tela::fechou, this, [this] { if (m_estado == QLatin1String("gravando") || m_estado == QLatin1String("pausado")) Parar(); });
        m_relogio.setInterval(1000);
        connect(&m_relogio, &QTimer::timeout, this, &Gravacao::avisar);
    }
    void comecar() { if (!m_tela.pedir()) return; }

public Q_SLOTS:
    Q_SCRIPTABLE QString Estado() const { return m_estado; }
    Q_SCRIPTABLE int Segundos() const { return segundos(); }
    Q_SCRIPTABLE bool ComMicrofone() const { return m_mic; }
    // Cada pedido espera o trecho anterior terminar de fechar (o vídeo leva um instante para fechar o arquivo):
    // o que chegar nesse meio-tempo fica guardado e roda em seguida (o último pedido vale).
    Q_SCRIPTABLE void Parar() { pedir(QStringLiteral("parar")); }
    Q_SCRIPTABLE void Pausar() { pedir(QStringLiteral("pausar")); }
    Q_SCRIPTABLE void Continuar() { pedir(QStringLiteral("continuar")); }
    // ligar ou desligar o microfone no meio: o trecho atual termina e começa outro com (ou sem) ele
    Q_SCRIPTABLE void Microfone(bool ligar)
    {
        if (ligar == m_mic) return;
        m_mic = ligar;
        avisar();
        if (m_estado == QLatin1String("gravando")) pedir(QStringLiteral("trocar"));
    }
    Q_SCRIPTABLE void Cancelar() { pedir(QStringLiteral("cancelar")); }
Q_SIGNALS:
    Q_SCRIPTABLE void Mudou(const QString &estado, int segundos, bool microfone);

private:
    void pedir(const QString &o)
    {
        qInfo("athena-gravar-tela: pedido %s (estado %s%s)", qPrintable(o), qPrintable(m_estado), m_fechando ? ", fechando trecho" : "");
        if (m_estado == QLatin1String("salvando") || m_estado == QLatin1String("cancelando")) return;
        if (m_fechando) { if (m_pendente != QLatin1String("parar") && m_pendente != QLatin1String("cancelar")) m_pendente = o; return; }
        fazer(o);
    }
    void fazer(const QString &o)
    {
        const bool gravando = m_estado == QLatin1String("gravando");
        if (o == QLatin1String("parar")) {
            if (m_estado == QLatin1String("comecando")) { m_pendente = o; return; }
            mudar(QStringLiteral("salvando"));
            fecharTrecho([this] { salvar(); });
        } else if (o == QLatin1String("cancelar")) {
            m_cancelar = true;
            mudar(QStringLiteral("cancelando"));
            fecharTrecho([this] { QDir(m_pasta).removeRecursively(); avisarBarra(QStringLiteral("gravacao-cancelada"), QString()); sairDeVez("athena-gravar-tela", "cancelada"); });
        } else if (o == QLatin1String("pausar") && gravando) {
            mudar(QStringLiteral("pausado"));
            fecharTrecho([] {});
        } else if (o == QLatin1String("continuar") && m_estado == QLatin1String("pausado")) {
            comecarTrecho();
        } else if (o == QLatin1String("trocar") && gravando) {
            fecharTrecho([this] { if (m_estado == QLatin1String("gravando")) comecarTrecho(); });
        }
    }
    void depoisDeFechar()
    {
        const QString p = m_pendente;
        m_pendente.clear();
        if (!p.isEmpty()) fazer(p);
    }
    int segundos() const { return int((m_acumulado + (m_rec ? m_cronometro.elapsed() : 0)) / 1000); }
    void avisar() { Q_EMIT Mudou(m_estado, segundos(), m_mic); }
    void mudar(const QString &e) { m_estado = e; avisar(); }
    void erro(const QString &texto)
    {
        avisarBarra(QStringLiteral("gravacao-erro"), texto);
        QDir(m_pasta).removeRecursively();
        QTimer::singleShot(200, qApp, [] { sairDeVez("athena-gravar-tela", "erro"); });
    }

    QProcess *gravarSom(const QString &arq, bool doComputador)
    {
        auto *p = new QProcess(this);
        QStringList a{QStringLiteral("--rate"), QStringLiteral("48000"), QStringLiteral("--channels"), QStringLiteral("2"), QStringLiteral("--format"), QStringLiteral("s16")};
        // o som do computador: o "monitor" da saída de som em uso (o que sai nos alto-falantes ou no fone)
        if (doComputador) a << QStringLiteral("-P") << QStringLiteral("{ stream.capture.sink=true node.name=athena-gravar-som }");
        else a << QStringLiteral("-P") << QStringLiteral("{ node.name=athena-gravar-microfone }");
        a << arq;
        p->start(QStringLiteral("pw-record"), a);
        return p;
    }

    void comecarTrecho()
    {
        const int n = m_trechos.size();
        auto *rec = new PipeWireRecord(this);
        rec->setNodeId(m_no);
        const auto sugeridos = rec->suggestedEncoders();
        rec->setEncoder(sugeridos.contains(PipeWireBaseEncodedStream::H264Main) ? PipeWireBaseEncodedStream::H264Main
                        : sugeridos.isEmpty() ? PipeWireBaseEncodedStream::VP9 : sugeridos.first());
        rec->setMaxFramerate(30, 1);
        Trecho t;
        t.video = m_pasta + QStringLiteral("/trecho-%1.%2").arg(n).arg(rec->extension());
        m_extensao = rec->extension();
        rec->setOutput(t.video);
        connect(rec, &PipeWireBaseEncodedStream::errorFound, this, [](const QString &e) { qWarning("athena-gravar-tela: erro do gravador: %s", qPrintable(e)); });
        connect(rec, &PipeWireBaseEncodedStream::stateChanged, this, [rec] { qInfo("athena-gravar-tela: estado do vídeo %d", int(rec->state())); });
        qInfo("athena-gravar-tela: trecho %d em %s (codificador %d, nó %u)", n, qPrintable(rec->extension()), int(rec->encoder()), m_no);
        rec->setActive(true);
        t.sons << m_pasta + QStringLiteral("/som-%1.wav").arg(n);
        m_sons = {gravarSom(t.sons.last(), true)};
        if (m_mic) { t.sons << m_pasta + QStringLiteral("/mic-%1.wav").arg(n); m_sons << gravarSom(t.sons.last(), false); }
        m_trechos << t;
        m_rec = rec;
        m_cronometro.start();
        mudar(QStringLiteral("gravando"));
        m_relogio.start();
    }

    // termina o trecho: o vídeo fecha o arquivo (estado volta a Idle) e o som para (SIGINT: o WAV fica completo)
    void fecharTrecho(std::function<void()> depois)
    {
        m_relogio.stop();
        if (!m_rec) { depois(); return; }
        m_fechando = true;
        m_acumulado += m_cronometro.elapsed();
        auto *rec = m_rec; m_rec = nullptr;
        for (QProcess *p : std::as_const(m_sons)) { ::kill(pid_t(p->processId()), SIGINT); }
        auto sons = m_sons; m_sons.clear();
        auto pronto = [this, rec, sons, depois] {
            for (QProcess *p : sons) { if (!p->waitForFinished(3000)) p->kill(); p->deleteLater(); }
            rec->deleteLater();
            m_fechando = false;
            qInfo("athena-gravar-tela: trecho fechado (%s)", qPrintable(m_trechos.isEmpty() ? QString() : QString::number(QFileInfo(m_trechos.last().video).size())));
            avisar();
            depois();
            depoisDeFechar();
        };
        if (rec->state() == PipeWireBaseEncodedStream::Idle) { rec->setActive(false); QTimer::singleShot(300, this, pronto); return; }
        auto *limite = new QTimer(this);
        limite->setSingleShot(true);
        auto feito = std::make_shared<bool>(false);
        auto acabar = [pronto, feito, limite] { if (*feito) return; *feito = true; limite->deleteLater(); pronto(); };
        connect(rec, &PipeWireBaseEncodedStream::stateChanged, this, [rec, acabar] { if (rec->state() == PipeWireBaseEncodedStream::Idle) acabar(); });
        connect(limite, &QTimer::timeout, this, acabar);
        limite->start(60000);   // se o codificador travar, segue com o que já foi gravado
        rec->setActive(false);
    }

    void salvar()
    {
        if (m_cancelar) return;
        const QString videos = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
        QDir().mkpath(videos);
        const QString ext = m_extensao == QLatin1String("mp4") ? QStringLiteral("mp4") : QStringLiteral("mkv");
        const QString nome = QStringLiteral("Gravação de tela ") + QDateTime::currentDateTime().toString(QStringLiteral("dd-MM HH'h'mm"));
        QString saida = videos + QLatin1Char('/') + nome + QLatin1Char('.') + ext;
        for (int i = 2; QFileInfo::exists(saida); ++i) saida = videos + QLatin1Char('/') + nome + QStringLiteral(" %1.").arg(i) + ext;
        const auto trechos = m_trechos;
        const QString pasta = m_pasta;
        auto *w = new QFutureWatcher<QJsonObject>(this);
        connect(w, &QFutureWatcher<QJsonObject>::finished, this, [this, w] {
            const QJsonObject r = w->result();
            w->deleteLater();
            if (r.value(QStringLiteral("ok")).toBool()) avisarBarra(QStringLiteral("gravacao-salva"), QString::fromUtf8(QJsonDocument(r).toJson(QJsonDocument::Compact)));
            else avisarBarra(QStringLiteral("gravacao-erro"), r.value(QStringLiteral("erro")).toString());
            QDir(m_pasta).removeRecursively();
            QTimer::singleShot(300, qApp, [] { sairDeVez("athena-gravar-tela", "salva"); });
        });
        w->setFuture(QtConcurrent::run([trechos, saida, pasta] {
            Juntar j;
            QJsonObject r;
            if (!j.fazer(trechos, saida)) {
                QFile::remove(saida);
                r.insert(QStringLiteral("ok"), false);
                r.insert(QStringLiteral("erro"), QStringLiteral("A gravação não foi salva: ") + j.erro);
                return r;
            }
            // a miniatura fica junto dos outros caches da Athena (a pasta da gravação é apagada)
            QString mini;
            if (j.miniatura.width() > 1) {
                mini = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/ultima-gravacao.jpg");
                j.miniatura.save(mini, "JPEG", 88);
            }
            r.insert(QStringLiteral("ok"), true);
            r.insert(QStringLiteral("caminho"), saida);
            r.insert(QStringLiteral("segundos"), j.segundos);
            r.insert(QStringLiteral("bytes"), double(QFileInfo(saida).size()));
            r.insert(QStringLiteral("miniatura"), mini);
            Q_UNUSED(pasta);
            return r;
        }));
    }

    Tela m_tela;
    quint32 m_no = 0;
    QString m_pasta, m_estado = QStringLiteral("comecando"), m_extensao = QStringLiteral("mp4");
    QList<Trecho> m_trechos;
    PipeWireRecord *m_rec = nullptr;
    QList<QProcess *> m_sons;
    QElapsedTimer m_cronometro;
    qint64 m_acumulado = 0;
    QTimer m_relogio;
    bool m_mic = false, m_cancelar = false, m_fechando = false;
    QString m_pendente;
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setDesktopFileName(QStringLiteral("athena-gravar-tela"));
    auto bus = QDBusConnection::sessionBus();
    // já gravando: o atalho de novo (ou "athena-gravar-tela parar") para e salva; "pausar", "cancelar" também
    if (!bus.registerService(QStringLiteral("org.athena.GravarTela"))) {
        const QString pedido = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QStringLiteral("parar");
        const QString metodo = pedido == QLatin1String("cancelar") ? QStringLiteral("Cancelar")
                               : pedido == QLatin1String("pausar") ? QStringLiteral("Pausar") : QStringLiteral("Parar");
        bus.call(QDBusMessage::createMethodCall(QStringLiteral("org.athena.GravarTela"), QStringLiteral("/"), QStringLiteral("org.athena.GravarTela"), metodo), QDBus::Block, 2000);
        return 0;
    }
    Gravacao g;
    bus.registerObject(QStringLiteral("/"), &g, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals);
    if (argc > 1 && QString::fromLocal8Bit(argv[1]) == QLatin1String("--microfone")) g.Microfone(true);
    QTimer::singleShot(0, &g, &Gravacao::comecar);
    return app.exec();
}
#include "gravartela.moc"
