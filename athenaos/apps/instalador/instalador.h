#pragma once
// Instalador da Athena OS: o app só desenha as telas; quem mexe no disco é /usr/libexec/athena/athena-instalar
// (como root, pelo pkexec). As senhas vão pela entrada padrão do programa e nunca para arquivo, registro ou tela.
#include <QClipboard>
#include <QDate>
#include <QDateTime>
#include <QPageSize>
#include <QSet>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QObject>
#include <QPainter>
#include <QPdfWriter>
#include <QProcess>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

class Instalador : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList discos READ discos NOTIFY discosMudaram)
    Q_PROPERTY(QString versao READ versao CONSTANT)
    Q_PROPERTY(bool procurando READ procurando NOTIFY discosMudaram)
    Q_PROPERTY(int passo READ passo NOTIFY andamento)
    Q_PROPERTY(int pct READ pct NOTIFY andamento)
    Q_PROPERTY(QString erro READ erro NOTIFY andamento)
    Q_PROPERTY(bool terminou READ terminou NOTIFY andamento)
    Q_PROPERTY(bool instalando READ instalando NOTIFY andamento)
    Q_PROPERTY(qint64 inicio READ inicio NOTIFY andamento)
    Q_PROPERTY(bool uefi READ uefi CONSTANT)
    Q_PROPERTY(QString nomeUsuario READ nomeUsuario CONSTANT)
    Q_PROPERTY(QVariantMap pendrive READ pendrive NOTIFY pendriveMudou)
public:
    static constexpr const char *PROGRAMA = "/usr/libexec/athena/athena-instalar";

    explicit Instalador(QObject *pai = nullptr) : QObject(pai) {}

    QVariantList discos() const { return m_discos; }
    bool procurando() const { return m_procurando; }
    int passo() const { return m_passo; }
    int pct() const { return m_pct; }
    QString erro() const { return m_erro; }
    bool terminou() const { return m_terminou; }
    bool instalando() const { return m_instalando; }
    qint64 inicio() const { return m_inicio; }
    bool uefi() const { return QFile::exists(QStringLiteral("/sys/firmware/efi")); }
    QString nomeUsuario() const { return qEnvironmentVariable("USER"); }

    // SOMENTE TESTE (--demo): os discos do desenho, para fotografar as telas na máquina virtual
    void usarDiscosDoDesenho()
    {
        auto d = [](QString cam, qint64 b, QString mod, QString tran, bool win, qint64 bw, qint64 usado, bool vivo) {
            return QVariantMap{{QStringLiteral("caminho"), cam}, {QStringLiteral("bytes"), b}, {QStringLiteral("modelo"), mod},
                               {QStringLiteral("transporte"), tran}, {QStringLiteral("rotacional"), false}, {QStringLiteral("windows"), win},
                               {QStringLiteral("bitlocker"), false}, {QStringLiteral("parteWindows"), win ? cam + QStringLiteral("p3") : QString()},
                               {QStringLiteral("bytesWindows"), bw}, {QStringLiteral("minimoWindows"), usado + 8000000000LL},
                               {QStringLiteral("usado"), usado}, {QStringLiteral("gpt"), true}, {QStringLiteral("livreEsp"), 70000000LL},
                               {QStringLiteral("pendrive"), vivo}};
        };
        m_discos = {d(QStringLiteral("/dev/nvme0n1"), 1000204886016LL, QStringLiteral("Samsung 980"), QStringLiteral("nvme"), true, 999000000000LL, 612000000000LL, false),
                    d(QStringLiteral("/dev/sda"), 480103981056LL, QStringLiteral("SSD Kingston"), QStringLiteral("sata"), false, 0, 0, false),
                    d(QStringLiteral("/dev/sdb"), 128043712512LL, QStringLiteral("Pendrive da Athena"), QStringLiteral("usb"), false, 0, 0, true)};
        m_pen = {{QStringLiteral("caminho"), QStringLiteral("/dev/sdb")}, {QStringLiteral("bytes"), 128043712512LL}, {QStringLiteral("modelo"), QStringLiteral("SanDisk Ultra")},
                 {QStringLiteral("transporte"), QStringLiteral("usb")}, {QStringLiteral("athena"), 2400000000LL}, {QStringLiteral("livre"), 125000000000LL},
                 {QStringLiteral("ja"), false}, {QStringLiteral("achou"), true}};
        m_demo = true;
        Q_EMIT discosMudaram();
        Q_EMIT pendriveMudou();
    }
    void demoAndamento(int passo, int pct) { m_passo = passo; m_pct = pct; m_instalando = passo < 6; m_terminou = passo >= 6; m_inicio = QDateTime::currentMSecsSinceEpoch() - 240000; Q_EMIT andamento(); }

    // a versão de verdade desta ISO (o /etc/os-release diz "Athena OS 1.3")
    QString versao() const { return QSysInfo::prettyProductName().remove(QStringLiteral("Athena OS")).trimmed(); }
    Q_INVOKABLE void procurarDiscos()
    {
        if (m_demo || m_procurando) return;
        m_procurando = true;
        Q_EMIT discosMudaram();
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] {
            QVariantList lista;
            const auto linhas = QString::fromUtf8(p->readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
            for (const QString &l : linhas) {
                const QStringList c = l.split(QLatin1Char('\t'));
                if (c.size() < 16 || c[0] != QLatin1String("DISCO")) continue;
                lista << QVariantMap{{QStringLiteral("caminho"), c[1]}, {QStringLiteral("bytes"), c[2].toLongLong()},
                                     {QStringLiteral("modelo"), c[3]}, {QStringLiteral("transporte"), c[4]},
                                     {QStringLiteral("rotacional"), c[5] == QLatin1String("1")}, {QStringLiteral("windows"), c[6] == QLatin1String("1")},
                                     {QStringLiteral("bitlocker"), c[7] == QLatin1String("1")}, {QStringLiteral("parteWindows"), c[8]},
                                     {QStringLiteral("bytesWindows"), c[9].toLongLong()}, {QStringLiteral("minimoWindows"), c[10].toLongLong()},
                                     {QStringLiteral("usado"), c[11].toLongLong()}, {QStringLiteral("gpt"), c[12] == QLatin1String("1")},
                                     {QStringLiteral("livreEsp"), c[14].toLongLong()}, {QStringLiteral("pendrive"), c[15] == QLatin1String("1")}};
            }
            m_discos = lista;
            m_procurando = false;
            p->deleteLater();
            Q_EMIT discosMudaram();
        });
        p->start(QStringLiteral("pkexec"), {QString::fromLatin1(PROGRAMA), QStringLiteral("discos")});
    }

    // escolhas: disco, modo ("inteiro"|"aolado"), athenaBytes, nome, usuario, computador, entrarDireto, senhaDisco, senhaConta, codigo,
    //           teclado ("br"|"us-intl"), fuso ("America/Sao_Paulo"...), modelo
    Q_INVOKABLE void instalar(const QVariantMap &e)
    {
        auto v = [&e](const char *k) { return e.value(QString::fromLatin1(k)).toString(); };
        rodar(QStringLiteral("instalar"), {
            {"DISCO", v("disco")}, {"MODO", v("modo")}, {"ATHENA_BYTES", QString::number(e.value(QStringLiteral("athenaBytes")).toLongLong())},
            {"NOME", v("nome")}, {"USUARIO", v("usuario")}, {"COMPUTADOR", v("computador")},
            {"ENTRAR_DIRETO", e.value(QStringLiteral("entrarDireto")).toBool() ? QStringLiteral("1") : QStringLiteral("0")},
            {"TECLADO", v("teclado")}, {"FUSO", v("fuso")}, {"MODELO", v("modelo")},
            {"SENHA_DISCO", v("senhaDisco")}, {"SENHA_CONTA", v("senhaConta")}, {"CODIGO", v("codigo")}, {"FOTO", m_foto}});
    }

    // guardar no pendrive: tamanho (bytes), senha, mesma (a conta ao vivo passa a usar a mesma senha)
    Q_INVOKABLE void guardarNoPendrive(const QVariantMap &e)
    {
        rodar(QStringLiteral("persistencia"), {
            {"TAMANHO", QString::number(e.value(QStringLiteral("tamanho")).toLongLong())},
            {"MESMA", e.value(QStringLiteral("mesma")).toBool() ? QStringLiteral("1") : QStringLiteral("0")},
            {"SENHA_PEN", e.value(QStringLiteral("senha")).toString()}});
    }

    QVariantMap pendrive() const { return m_pen; }
    Q_INVOKABLE void procurarPendrive()
    {
        if (m_demo) return;
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p] {
            const QStringList c = QString::fromUtf8(p->readAllStandardOutput()).trimmed().split(QLatin1Char('\t'));
            if (c.size() >= 9 && c[0] == QLatin1String("PEN"))
                m_pen = {{QStringLiteral("caminho"), c[1]}, {QStringLiteral("bytes"), c[2].toLongLong()}, {QStringLiteral("modelo"), c[3]},
                         {QStringLiteral("transporte"), c[4]}, {QStringLiteral("athena"), c[5].toLongLong()}, {QStringLiteral("livre"), c[7].toLongLong()},
                         {QStringLiteral("ja"), c[8] == QLatin1String("1")}, {QStringLiteral("achou"), true}};
            else m_pen = {{QStringLiteral("achou"), false}};
            p->deleteLater();
            Q_EMIT pendriveMudou();
        });
        p->start(QStringLiteral("pkexec"), {QString::fromLatin1(PROGRAMA), QStringLiteral("pendrive")});
    }

    void rodar(const QString &acao, const QList<QPair<const char *, QString>> &linhas)
    {
        if (m_instalando) return;
        m_erro.clear(); m_passo = 1; m_pct = 0; m_terminou = false; m_instalando = true;
        m_inicio = QDateTime::currentMSecsSinceEpoch();
        Q_EMIT andamento();
        if (m_demo) return;
        m_proc = new QProcess(this);
        connect(m_proc, &QProcess::readyReadStandardOutput, this, [this] {
            while (m_proc->canReadLine()) {
                const QString l = QString::fromUtf8(m_proc->readLine()).trimmed();
                if (l.startsWith(QLatin1String("PASSO "))) m_passo = l.mid(6).toInt();
                else if (l.startsWith(QLatin1String("PCT "))) m_pct = qBound(0, l.mid(4).toInt(), 100);
                else if (l.startsWith(QLatin1String("ERRO "))) m_erro = l.mid(5);
                else if (l == QLatin1String("FIM")) { m_terminou = true; m_passo = 6; }
                Q_EMIT andamento();
            }
        });
        connect(m_proc, &QProcess::finished, this, [this](int codigo, QProcess::ExitStatus st) {
            m_instalando = false;
            if (!m_terminou && m_erro.isEmpty())
                m_erro = (codigo == 126 || codigo == 127) ? QStringLiteral("É preciso a sua permissão.")
                                                         : QStringLiteral("Parou sem terminar (código %1).").arg(st == QProcess::CrashExit ? -1 : codigo);
            m_proc->deleteLater(); m_proc = nullptr;
            Q_EMIT andamento();
        });
        m_proc->start(QStringLiteral("pkexec"), {QString::fromLatin1(PROGRAMA), acao});
        for (const auto &[chave, valor] : linhas) {
            QString val = valor; val.remove(QLatin1Char('\n')).remove(QLatin1Char('\r'));
            m_proc->write(QByteArray(chave) + '=' + val.toUtf8() + '\n');
        }
        m_proc->write("FIM\n");
        m_proc->closeWriteChannel();
    }

    // código de recuperação: 8 grupos de 4 (32 letras e números sem os parecidos: 160 bits)
    Q_INVOKABLE QString gerarCodigo() const
    {
        static const char *ab = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
        QStringList g;
        for (int i = 0; i < 8; i++) {
            QString s;
            for (int j = 0; j < 4; j++) s += QLatin1Char(ab[QRandomGenerator::system()->bounded(32)]);
            g << s;
        }
        return g.join(QLatin1Char('-'));
    }

    // força da senha: 0 (vazia) a 4 (muito forte), pelo tamanho, variedade e frases com várias palavras
    Q_INVOKABLE int forca(const QString &s) const
    {
        if (s.isEmpty()) return 0;
        int tipos = 0;
        if (s.contains(QRegularExpression(QStringLiteral("[a-zà-ÿ]")))) tipos++;
        if (s.contains(QRegularExpression(QStringLiteral("[A-ZÀ-Ý]")))) tipos++;
        if (s.contains(QRegularExpression(QStringLiteral("[0-9]")))) tipos++;
        if (s.contains(QRegularExpression(QStringLiteral("[^a-zA-Z0-9à-ÿÀ-Ý ]")))) tipos++;
        const int palavras = s.split(QLatin1Char(' '), Qt::SkipEmptyParts).size();
        QSet<QChar> unicos(s.begin(), s.end());
        if (s.size() < 8 || unicos.size() < 4) return 1;
        if (s.size() >= 20 && (palavras >= 4 || tipos >= 3)) return 4;
        if (s.size() >= 14 && (palavras >= 3 || tipos >= 3)) return 3;
        if (s.size() >= 10 && tipos >= 2) return 2;
        return 1;
    }

    // pendrives e HDs externos montados (para salvar o código de recuperação), fora o pendrive da Athena
    Q_INVOKABLE QVariantList pendrives() const
    {
        QVariantList l;
        const QString u = qEnvironmentVariable("USER");
        for (const QString &base : {QStringLiteral("/media/") + u, QStringLiteral("/run/media/") + u}) {
            const QDir d(base);
            for (const QString &n : d.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                const QString c = d.filePath(n);
                if (c.startsWith(QLatin1String("/run/live"))) continue;
                l << QVariantMap{{QStringLiteral("nome"), n}, {QStringLiteral("caminho"), c}};
            }
        }
        return l;
    }

    // foto da conta: corta o meio da imagem num quadrado de 512 px (PNG) e guarda até instalar
    Q_INVOKABLE QUrl prepararFoto(const QUrl &arquivo)
    {
        QImageReader leitor(arquivo.toLocalFile());
        leitor.setAutoTransform(true);
        const QImage img = leitor.read();
        if (img.isNull()) return {};
        const int l = qMin(img.width(), img.height());
        const QImage foto = img.copy((img.width() - l) / 2, (img.height() - l) / 2, l, l)
                                .scaled(512, 512, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
        m_foto = QStandardPaths::writableLocation(QStandardPaths::TempLocation) + QStringLiteral("/athena-foto-conta.png");
        QFile::remove(m_foto);
        if (!foto.save(m_foto, "PNG")) { m_foto.clear(); return {}; }
        QUrl u = QUrl::fromLocalFile(m_foto);
        u.setQuery(QStringLiteral("v=%1").arg(QDateTime::currentMSecsSinceEpoch()));
        return u;
    }

    Q_INVOKABLE void copiar(const QString &t) const { QGuiApplication::clipboard()->setText(t); }

    // salva o código num arquivo de texto (num pendrive, de preferência)
    Q_INVOKABLE bool salvarCodigo(const QString &pasta, const QString &codigo, const QString &disco) const
    {
        QFile f(QDir(pasta).filePath(QStringLiteral("Codigo de recuperacao da Athena.txt")));
        if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
        f.write(QStringLiteral("Código de recuperação da Athena OS\n\n%1\n\nDisco: %2 · criado em %3\n\n"
                               "Ele destranca o disco se a senha for esquecida. Guarde longe do computador.\n")
                    .arg(codigo, disco, QDate::currentDate().toString(QStringLiteral("dd/MM/yyyy"))).toUtf8());
        return true;
    }

    // imprimir: uma folha em PDF aberta no leitor de documentos (que imprime)
    Q_INVOKABLE void imprimirCodigo(const QString &codigo, const QString &disco) const
    {
        const QString arq = QStandardPaths::writableLocation(QStandardPaths::TempLocation) + QStringLiteral("/codigo-athena.pdf");
        QPdfWriter pdf(arq);
        pdf.setPageSize(QPageSize(QPageSize::A4));
        pdf.setResolution(300);
        QPainter p(&pdf);
        QFont t(QStringLiteral("Inter")); t.setPointSize(18); t.setWeight(QFont::Bold);
        p.setFont(t); p.drawText(QRect(0, 200, pdf.width(), 200), Qt::AlignHCenter, QStringLiteral("Código de recuperação da Athena OS"));
        QFont m(QStringLiteral("JetBrains Mono")); m.setStyleHint(QFont::Monospace); m.setPointSize(22); m.setWeight(QFont::DemiBold);
        p.setFont(m);
        const QStringList g = codigo.split(QLatin1Char('-'));
        p.drawText(QRect(0, 700, pdf.width(), 300), Qt::AlignHCenter, g.mid(0, 4).join(QStringLiteral("   ")));
        p.drawText(QRect(0, 1000, pdf.width(), 300), Qt::AlignHCenter, g.mid(4, 4).join(QStringLiteral("   ")));
        QFont n(QStringLiteral("Inter")); n.setPointSize(11);
        p.setFont(n);
        p.drawText(QRect(200, 1500, pdf.width() - 400, 800), Qt::AlignHCenter | Qt::TextWordWrap,
                   QStringLiteral("Disco: %1 · criado em %2\n\nDigite com os tracinhos: %3\n\nEle destranca o disco se a senha for esquecida. "
                                  "Guarde longe do computador.").arg(disco, QDate::currentDate().toString(QStringLiteral("dd/MM/yyyy")), codigo));
        p.end();
        QDesktopServices::openUrl(QUrl::fromLocalFile(arq));
    }

    Q_INVOKABLE void sair() const { QCoreApplication::quit(); }
    Q_INVOKABLE void reiniciar() const { QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")}); }

Q_SIGNALS:
    void discosMudaram();
    void andamento();
    void pendriveMudou();

private:
    QVariantList m_discos;
    QVariantMap m_pen;
    bool m_procurando = false, m_demo = false, m_terminou = false, m_instalando = false;
    int m_passo = 0, m_pct = 0;
    qint64 m_inicio = 0;
    QString m_erro, m_foto;
    QProcess *m_proc = nullptr;
};
