#pragma once
// Busca da Athena (Alt+Espaço, a lupa da barra e digitar na área de trabalho): apps, páginas das Configurações, arquivos,
// notas, compromissos, contas, conversões, datas, ações do sistema e internet. Mora na barra (dentro do plasmashell) para abrir
// na hora. Nada fica rodando nem guardado: a lista de nomes dos arquivos é lida ao abrir e solta 2 minutos depois de fechar.
#include "../../apps/comum/contas.h"
#include "../../apps/comum/hora.h"
#include "../../apps/comum/contas_feitas.h"
#include "../../apps/comum/resumo_nota.h"
#include <KApplicationTrader>
#include <KConfigGroup>
#include <KIO/ApplicationLauncherJob>
#include <KIO/Global>
#include <KIO/OpenUrlJob>
#include <KService>
#include <KServiceAction>
#include <KSharedConfig>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QClipboard>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QMimeData>
#include <QMimeDatabase>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <QXmlStreamReader>
#include <atomic>
#include <dirent.h>
#include <malloc.h>
#include <memory>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

struct ListaDeArquivos {
    struct Item { QByteArray caminho, nome; bool pasta; };     // nome: sem acento e em minúsculas, para comparar
    std::vector<Item> itens;
};

// nome para comparar: minúsculas e sem acento (caminho curto para o que já é ASCII)
inline QByteArray paraComparar(const QByteArray &n)
{
    bool ascii = true;
    for (const char c : n) if (uchar(c) & 0x80) { ascii = false; break; }
    return ascii ? n.toLower() : Contas::semAcento(QString::fromUtf8(n)).toUtf8();
}

inline void lerPasta(ListaDeArquivos &l, const QByteArray &pasta, dev_t disco, int fundo, const std::atomic<int> &vale, int minha)
{
    if (fundo > 12 || l.itens.size() > 300000 || vale != minha) return;
    DIR *d = opendir(pasta.constData());
    if (!d) return;
    struct stat st;
    if (fstat(dirfd(d), &st) != 0 || st.st_dev != disco) { closedir(d); return; }     // cofres abertos, nuvem e pendrives ficam de fora
    std::vector<QByteArray> dentro;
    while (const dirent *e = readdir(d)) {
        if (e->d_name[0] == '.') continue;
        const QByteArray n(e->d_name);
        bool ePasta = e->d_type == DT_DIR;
        if (e->d_type == DT_UNKNOWN) { struct stat s; ePasta = fstatat(dirfd(d), e->d_name, &s, AT_SYMLINK_NOFOLLOW) == 0 && S_ISDIR(s.st_mode); }
        const QByteArray c = pasta + '/' + n;
        l.itens.push_back({c, paraComparar(n), ePasta});
        if (ePasta && n != "node_modules" && n != "__pycache__" && n != "drive_c") dentro.push_back(c);
    }
    closedir(d);
    for (const QByteArray &c : dentro) lerPasta(l, c, disco, fundo + 1, vale, minha);
}

class Busca : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList secoes READ secoes NOTIFY mudou)
    Q_PROPERTY(QStringList sugestoes READ sugestoes NOTIFY sugestoesMudou)
    Q_PROPERTY(QString resultadoDe MEMBER m_resultadoDe NOTIFY mudou)      // o texto a que a lista atual responde
public:
    explicit Busca(QObject *pai) : QObject(pai)
    {
        m_adiar.setSingleShot(true); m_adiar.setInterval(35);
        connect(&m_adiar, &QTimer::timeout, this, &Busca::rodar);
        m_soltar.setSingleShot(true); m_soltar.setInterval(120000);
        connect(&m_soltar, &QTimer::timeout, this, [this] { ++m_vale; m_arquivos.reset(); m_apps.clear(); m_paginas.clear(); m_notas.clear(); malloc_trim(0); });
    }
    ~Busca() override { ++m_vale; ++m_geracao; m_fila.waitForDone(); }
    QVariantList secoes() const { return m_secoes; }

    // as últimas buscas (se a pessoa deixar) e, para quem está começando, exemplos do que dá para perguntar
    QStringList sugestoes() const
    {
        QStringList r;
        if (lembrar()) r = recentes().mid(0, 4);
        for (const QString &e : {QStringLiteral("25% de 480"), QStringLiteral("12 dólares em reais"), QStringLiteral("aumentar o brilho"), QStringLiteral("que dia cai 13 de março")})
            if (r.size() < 4 && !r.contains(e)) r << e;
        return r;
    }

public Q_SLOTS:
    void abrindo()
    {
        m_soltar.stop();
        m_texto.clear(); m_resultadoDe.clear(); m_secoes.clear(); Q_EMIT mudou(); Q_EMIT sugestoesMudou();
        KSharedConfig::openConfig(QStringLiteral("athenarc"))->reparseConfiguration();
        lerApps(); lerNotas(); lerAgenda();
        if (!vale("arquivos")) { m_arquivos.reset(); return; }
        const int minha = ++m_vale;
        const QByteArray casa = QFile::encodeName(QDir::homePath());
        m_fila.start([this, minha, casa] {
            auto l = std::make_shared<ListaDeArquivos>();
            struct stat st;
            if (stat(casa.constData(), &st) == 0) lerPasta(*l, casa, st.st_dev, 0, m_vale, minha);
            QMetaObject::invokeMethod(this, [this, l, minha] { if (minha != m_vale) return; m_arquivos = l; if (!m_texto.isEmpty()) rodar(); }, Qt::QueuedConnection);
        });
    }
    void fechando() { ++m_geracao; m_adiar.stop(); m_soltar.start(); }

    void procurar(const QString &t)
    {
        const QString n = t.simplified();
        if (n == m_texto) return;
        m_texto = n;
        if (n.isEmpty()) { ++m_geracao; m_adiar.stop(); m_secoes.clear(); m_resultadoDe.clear(); Q_EMIT mudou(); return; }
        m_adiar.start();
    }
    // resposta na hora (Enter apertado antes de a lista chegar)
    void jaAgora() { if (m_adiar.isActive()) { m_adiar.stop(); rodar(); } }

    // o que o Enter (ou o botão azul) faz com cada resultado. Devolve falso quando a janela deve continuar aberta
    bool abrir(const QVariantMap &i)
    {
        const QString tipo = i.value(QStringLiteral("tipo")).toString(), ch = i.value(QStringLiteral("chave")).toString();
        lembrarBusca();
        if (tipo == QLatin1String("app") || tipo == QLatin1String("pagina")) {
            const KService::Ptr s = KService::serviceByStorageId(ch.section(QLatin1Char('|'), 0, 0));
            if (!s) return false;
            if (tipo == QLatin1String("pagina")) {
                if (const QString x = ch.section(QLatin1Char('|'), 1); x.contains(QLatin1Char('#'))) { QProcess::startDetached(QStringLiteral("athena-configuracoes"), {QStringLiteral("--pagina"), x}); return true; }
                for (const KServiceAction &a : s->actions()) if (a.name() == ch.section(QLatin1Char('|'), 1)) { (new KIO::ApplicationLauncherJob(a))->start(); return true; }
                return false;
            }
            (new KIO::ApplicationLauncherJob(s))->start();
            QDBusConnection::sessionBus().send(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Doca"), QStringLiteral("org.athena.Doca"), QStringLiteral("TocarMotion")) << s->desktopEntryName());
            return true;
        }
        if (tipo == QLatin1String("arquivo")) { abrirArquivo(ch); return true; }
        if (tipo == QLatin1String("nota") || tipo == QLatin1String("evento")) {
            const bool nota = tipo == QLatin1String("nota");
            const KService::Ptr s = KService::serviceByDesktopName(i.value(QStringLiteral("app")).toString());
            if (!QStandardPaths::findExecutable(nota ? QStringLiteral("athena-notas") : QStringLiteral("athena-calendario")).isEmpty())
                QProcess::startDetached(nota ? QStringLiteral("athena-notas") : QStringLiteral("athena-calendario"), nota ? QStringList{QStringLiteral("--mostrar"), ch} : QStringList{QStringLiteral("--mostrar"), ch.section(QLatin1Char('\x1f'), 0, 0), QStringLiteral("--quando"), ch.section(QLatin1Char('\x1f'), 1)});
            else if (nota) abrirArquivo(ch);
            else if (s) (new KIO::ApplicationLauncherJob(s))->start();
            return true;
        }
        if (tipo == QLatin1String("resposta")) {
            QGuiApplication::clipboard()->setText(ch);
            // a conta feita aqui também aparece na lista da Calculadora
            if (const QString c = i.value(QStringLiteral("conta")).toString(); !c.isEmpty()) ContasFeitas::guardar(c, i.value(QStringLiteral("titulo")).toString());
            return true;
        }
        if (tipo == QLatin1String("internet")) { (new KIO::OpenUrlJob(QUrl(ch)))->start(); return true; }
        if (tipo == QLatin1String("acao")) return agir(ch);
        return false;
    }
    void mostrarNaPasta(const QString &c) { QProcess::startDetached(QStringLiteral("athena-arquivos"), {QStringLiteral("--selecionar"), c}); lembrarBusca(); }
    void compartilhar(const QString &c, int como)
    {
        if (como == 0) { auto *m = new QMimeData; m->setUrls({QUrl::fromLocalFile(c)}); m->setText(c); QGuiApplication::clipboard()->setMimeData(m); }
        else if (como == 1) QProcess::startDetached(QStringLiteral("xdg-email"), {QStringLiteral("--attach"), c});
        else if (como == 2) QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral(
            "i=$(kdeconnect-cli -a --id-only 2>/dev/null | head -1); if [ -n \"$i\" ]; then kdeconnect-cli -d \"$i\" --share \"$1\" && notify-send -a Busca -i smartphone 'Enviando para o celular' \"$(basename \"$1\")\"; "
            "else notify-send -a Busca -i smartphone 'Nenhum celular conectado' 'Ligue o celular em Configurações, Compartilhamento'; fi"), QStringLiteral("sh"), c});
        else QGuiApplication::clipboard()->setText(c);
    }
    void esquecer() { QFile::remove(arquivoRecentes()); Q_EMIT sugestoesMudou(); }

    // o que aparece à direita do resultado escolhido
    QVariantMap detalhe(const QVariantMap &i) const
    {
        const QString tipo = i.value(QStringLiteral("tipo")).toString(), ch = i.value(QStringLiteral("chave")).toString();
        QVariantMap d{{QStringLiteral("titulo"), i.value(QStringLiteral("titulo"))}, {QStringLiteral("texto"), QString()}, {QStringLiteral("foto"), QString()}, {QStringLiteral("botao"), QStringLiteral("Abrir")}};
        if (tipo == QLatin1String("arquivo")) {
            const QFileInfo f(ch);
            const QMimeType m = QMimeDatabase().mimeTypeForFile(f);
            const QString pasta = nomeDaPasta(f.absolutePath());
            if (f.isDir()) { const int n = QDir(ch).entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size(); d[QStringLiteral("texto")] = QStringLiteral("Pasta em %1, %2").arg(pasta, n == 0 ? QStringLiteral("vazia") : n == 1 ? QStringLiteral("1 item") : QStringLiteral("%1 itens").arg(n)); }
            else d[QStringLiteral("texto")] = QStringLiteral("%1 de %2, %3").arg(especie(m, f), dia(f.lastModified().date()), tamanho(f.size()));
            if (m.name().startsWith(QLatin1String("image/"))) d[QStringLiteral("foto")] = QUrl::fromLocalFile(ch).toString(QUrl::FullyEncoded);
            else if (m.inherits(QStringLiteral("text/plain")) && f.size() < 4 * 1024 * 1024) { QFile a(ch); if (a.open(QIODevice::ReadOnly)) d[QStringLiteral("trecho")] = QString::fromUtf8(a.read(700)).trimmed(); }
            d[QStringLiteral("arquivo")] = true;
        } else if (tipo == QLatin1String("app")) {
            const KService::Ptr s = KService::serviceByStorageId(ch);
            if (s) d[QStringLiteral("texto")] = !s->comment().isEmpty() ? s->comment() : s->genericName();
        } else if (tipo == QLatin1String("pagina")) d[QStringLiteral("texto")] = i.value(QStringLiteral("dentro")).toString().isEmpty() ? QStringLiteral("Página das Configurações") : QStringLiteral("Em Configurações, %1").arg(i.value(QStringLiteral("dentro")).toString());
        else if (tipo == QLatin1String("nota")) { d[QStringLiteral("texto")] = QStringLiteral("Nota de %1").arg(dia(QFileInfo(ch).lastModified().date())); d[QStringLiteral("trecho")] = i.value(QStringLiteral("trecho")); }
        else if (tipo == QLatin1String("evento")) d[QStringLiteral("texto")] = i.value(QStringLiteral("quando"));
        else if (tipo == QLatin1String("resposta")) { d[QStringLiteral("texto")] = i.value(QStringLiteral("sub")); d[QStringLiteral("botao")] = QStringLiteral("Copiar"); d[QStringLiteral("grande")] = true; }
        else if (tipo == QLatin1String("aviso")) { d[QStringLiteral("texto")] = i.value(QStringLiteral("sub")); d[QStringLiteral("botao")] = QString(); }
        else if (tipo == QLatin1String("acao")) { d[QStringLiteral("texto")] = i.value(QStringLiteral("sub")); d[QStringLiteral("botao")] = i.value(QStringLiteral("botao")); }
        else if (tipo == QLatin1String("internet")) { d[QStringLiteral("texto")] = QUrl(ch).host(); d[QStringLiteral("botao")] = ch.startsWith(QLatin1String("http")) && i.value(QStringLiteral("site")).toBool() ? QStringLiteral("Abrir o site") : QStringLiteral("Buscar"); }
        return d;
    }

Q_SIGNALS:
    void mudou();
    void sugestoesMudou();
    void pedirAcao(const QString &acao);       // as que o QML da barra faz (tema, luz noturna, não perturbe)

private:
    static KConfigGroup grupo() { return KSharedConfig::openConfig(QStringLiteral("athenarc"))->group(QStringLiteral("Busca")); }
    static bool vale(const char *o) { return grupo().readEntry(o, true); }
    static bool lembrar() { return grupo().readEntry("lembrar", true); }
    static QString arquivoRecentes() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/buscas"); }
    static QStringList recentes() { QFile f(arquivoRecentes()); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList(); }
    void lembrarBusca()
    {
        if (!lembrar() || m_texto.size() < 2 || m_texto.size() > 60) return;
        QStringList r = recentes(); r.removeAll(m_texto); r.prepend(m_texto);
        QDir().mkpath(QFileInfo(arquivoRecentes()).absolutePath());
        QSaveFile f(arquivoRecentes());
        if (f.open(QIODevice::WriteOnly)) { f.write(r.mid(0, 8).join(QLatin1Char('\n')).toUtf8()); f.commit(); }
    }
    static void abrirArquivo(const QString &c)
    {
        const QFileInfo f(c);
        if (f.isDir()) { QProcess::startDetached(QStringLiteral("athena-arquivos"), {c}); return; }
        auto *j = new KIO::OpenUrlJob(QUrl::fromLocalFile(c));
        j->setRunExecutables(false);
        j->start();
    }
    static QString tamanho(qint64 b)
    {
        const QLocale l = Contas::br();
        if (b < 1000) return QStringLiteral("%1 bytes").arg(b);
        const double k = b / 1000.; if (k < 1000) return l.toString(k, 'f', k < 10 ? 1 : 0) + QStringLiteral(" KB");
        const double m = k / 1000; if (m < 1000) return l.toString(m, 'f', m < 100 ? 1 : 0) + QStringLiteral(" MB");
        return l.toString(m / 1000, 'f', 1) + QStringLiteral(" GB");
    }
    static QString dia(const QDate &d)
    {
        const QDate h = QDate::currentDate();
        if (d == h) return QStringLiteral("hoje");
        if (d == h.addDays(-1)) return QStringLiteral("ontem");
        return Contas::br().toString(d, d.year() == h.year() ? QStringLiteral("d 'de' MMMM") : QStringLiteral("d 'de' MMMM 'de' yyyy"));
    }
    static QString nomeDaPasta(const QString &p)
    {
        if (p == QDir::homePath()) return QStringLiteral("Pasta pessoal");
        return QFileInfo(p).fileName();
    }
    static QString especie(const QMimeType &m, const QFileInfo &f)
    {
        const QString n = m.name();
        if (f.isDir()) return QStringLiteral("Pasta");
        if (n.startsWith(QLatin1String("image/"))) return n.contains(QLatin1String("svg")) || f.fileName().startsWith(QLatin1String("Captura")) ? QStringLiteral("Imagem") : QStringLiteral("Foto");
        if (n.startsWith(QLatin1String("video/"))) return QStringLiteral("Vídeo");
        if (n.startsWith(QLatin1String("audio/"))) return QStringLiteral("Música");
        if (n == QLatin1String("application/pdf")) return QStringLiteral("PDF");
        if (n.contains(QLatin1String("spreadsheet")) || n.contains(QLatin1String("excel")) || n == QLatin1String("text/csv")) return QStringLiteral("Planilha");
        if (n.contains(QLatin1String("presentation")) || n.contains(QLatin1String("powerpoint"))) return QStringLiteral("Apresentação");
        if (n.contains(QLatin1String("wordprocessing")) || n.contains(QLatin1String("msword")) || n.contains(QLatin1String("opendocument.text"))) return QStringLiteral("Documento");
        if (n.contains(QLatin1String("zip")) || n.contains(QLatin1String("compressed")) || n.contains(QLatin1String("-tar")) || n.contains(QLatin1String("rar"))) return QStringLiteral("Arquivo compactado");
        if (m.inherits(QStringLiteral("text/plain"))) return QStringLiteral("Texto");
        return QStringLiteral("Arquivo");
    }

    static QString semTraco(const QString &t) { return Contas::semAcento(t).remove(QLatin1Char('-')); }      // "wifi" acha Wi-Fi
    struct App { KService::Ptr s; QString nome, resto; };
    void lerApps()
    {
        m_apps.clear(); m_paginas.clear();
        if (vale("apps"))
            for (const KService::Ptr &s : KApplicationTrader::query([](const KService::Ptr &s) { return !s->noDisplay() && s->showInCurrentDesktop() && s->isApplication(); })) {
                const QString id = s->desktopEntryName();
                if (id == QLatin1String("athena-downloads") || id == QLatin1String("athena-lixeira")) continue;
                m_apps.append({s, Contas::semAcento(s->name()), Contas::semAcento(s->genericName() + QLatin1Char(' ') + s->keywords().join(QLatin1Char(' ')) + QLatin1Char(' ') + s->untranslatedName() + QLatin1Char(' ') + id)});
            }
        if (vale("configuracoes"))
            if (const KService::Ptr c = KService::serviceByDesktopName(QStringLiteral("athena-configuracoes")))
                { QHash<QString, QString> nomes;
                  for (const KServiceAction &a : c->actions()) { m_paginas.append({a.name(), a.text(), semTraco(a.text()), {}}); nomes.insert(a.name(), a.text()); }
                  // cada ajuste, não só o nome da página (a mesma lista da busca das Configurações)
                  nomes.insert(QStringLiteral("idioma"), nomes.value(QStringLiteral("sistema")));
                  if (QFile f(QStringLiteral("/usr/share/athena/ajustes.txt")); f.open(QIODevice::ReadOnly)) while (!f.atEnd()) {
                      const QStringList p = QString::fromUtf8(f.readLine()).trimmed().split(QLatin1Char('|')); if (p.size() < 2 || p[0].startsWith(QLatin1Char('#')) || p[1] == nomes.value(p[0])) continue;
                      m_paginas.append({p[0] + QLatin1Char('#') + p[1], p[1], semTraco(p[1]), semTraco(p.value(2)), nomes.value(p[0])});
                  } }
    }
    struct Nota { QString caminho, titulo, compara, trecho; };
    void lerNotas()
    {
        m_notas.clear();
        if (!vale("notas")) return;
        const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
        if (QFileInfo::exists(base + QStringLiteral("/athena/notas"))) { lerNotasDe(base + QStringLiteral("/athena/notas"), 0); return; }     // as antigas já foram trazidas para lá
        for (const QString &p : {base + QStringLiteral("/KDE/marknote"), base + QStringLiteral("/marknote"), QDir::homePath() + QStringLiteral("/Notes")}) lerNotasDe(p, 0);
    }
    void lerNotasDe(const QString &p, int fundo)
    {
        if (fundo > 3 || m_notas.size() > 3000) return;
        for (const QFileInfo &f : QDir(p).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot, QDir::Time)) {
            if (f.isDir()) { lerNotasDe(f.absoluteFilePath(), fundo + 1); continue; }
            if (f.suffix() == QLatin1String("trancada")) {      // só o nome dela aparece; o texto está cifrado
                QFile a(f.absoluteFilePath()); if (!a.open(QIODevice::ReadOnly)) continue; const QString n = QJsonDocument::fromJson(a.readAll()).object().value(QLatin1String("titulo")).toString();
                m_notas.append({f.absoluteFilePath(), n.isEmpty() ? QStringLiteral("Nota trancada") : n, Contas::semAcento(n), QStringLiteral("Nota trancada")}); continue;
            }
            if (f.suffix() != QLatin1String("md") || f.size() > 512 * 1024) continue;
            QFile a(f.absoluteFilePath()); if (!a.open(QIODevice::ReadOnly)) continue;
            const ResumoNota r = resumirNota(QString::fromUtf8(a.readAll())); const QString titulo = r.titulo.isEmpty() ? f.completeBaseName() : r.titulo;
            m_notas.append({f.absoluteFilePath(), titulo, Contas::semAcento(titulo + QLatin1Char('\n') + r.texto.left(20000)), r.trecho});
        }
    }
    struct Evento { QString id, titulo, compara; QDateTime quando; bool diaTodo = false, passou = false; };
    void lerAgenda()      // o índice que o Calendário da Athena deixa pronto: de cada compromisso, a próxima vez (ou a última, se já passou)
    {
        m_agenda.clear();
        if (!vale("notas")) return;
        QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/agenda.json")); if (!f.open(QIODevice::ReadOnly)) return;
        const qint64 agora = QDateTime::currentMSecsSinceEpoch(); QHash<QString, qsizetype> ja;
        for (const auto &x : QJsonDocument::fromJson(f.readAll()).object().value(QLatin1String("eventos")).toArray()) {
            const QJsonObject o = x.toObject(); const QString uid = o.value(QLatin1String("uid")).toString(); const qint64 ini = qint64(o.value(QLatin1String("ini")).toDouble()), fim = qint64(o.value(QLatin1String("fim")).toDouble());
            Evento e; e.id = uid + QLatin1Char('\x1f') + QString::number(qint64(o.value(QLatin1String("rid")).toDouble())); e.titulo = o.value(QLatin1String("titulo")).toString(); e.quando = QDateTime::fromMSecsSinceEpoch(ini); e.diaTodo = o.value(QLatin1String("diaTodo")).toBool();
            e.compara = Contas::semAcento(e.titulo + QLatin1Char(' ') + o.value(QLatin1String("onde")).toString()); e.passou = fim + (e.diaTodo ? 86400000 : 0) < agora;
            if (const auto v = ja.constFind(uid); v != ja.cend()) { if (m_agenda[*v].passou && (!e.passou || e.quando > m_agenda[*v].quando)) m_agenda[*v] = e; continue; }
            ja.insert(uid, m_agenda.size()); m_agenda.append(e);
        }
    }

    // nota de 0 a 100: o começo do nome vale mais que o começo de uma palavra, que vale mais que o meio
    static int pontos(const QString &nome, const QStringList &partes, const QString &tudo)
    {
        if (nome == tudo) return 100;
        if (nome.startsWith(tudo)) return 90;
        int menor = 100;
        for (const QString &p : partes) {
            int melhor = 0;
            for (int i = nome.indexOf(p); i >= 0; i = nome.indexOf(p, i + 1)) { melhor = qMax(melhor, i == 0 || !nome.at(i - 1).isLetterOrNumber() ? 70 : p.size() >= 3 ? 40 : 0); if (melhor == 70) break; }
            menor = qMin(menor, melhor);
        }
        return menor;
    }
    static QVariantMap item(const char *tipo, const QString &chave, const QString &titulo, const QString &lado, const QString &icone = {}, const QString &app = {}, const QString &foto = {})
    {
        return {{QStringLiteral("tipo"), QString::fromLatin1(tipo)}, {QStringLiteral("chave"), chave}, {QStringLiteral("titulo"), titulo}, {QStringLiteral("lado"), lado}, {QStringLiteral("icone"), icone}, {QStringLiteral("app"), app}, {QStringLiteral("foto"), foto}};
    }

    struct Acao { const char *id, *titulo, *sub, *botao, *icone, *frases; };
    static const QList<Acao> &acoes()
    {
        static const QList<Acao> a{
            {"brilho+", "Aumentar o brilho", "Deixa a tela um pouco mais clara. Enter de novo aumenta mais", "Aumentar", "sol", "aumentar o brilho|aumentar brilho|mais brilho|subir o brilho|clarear a tela|brilho"},
            {"brilho-", "Diminuir o brilho", "Deixa a tela um pouco mais escura. Enter de novo diminui mais", "Diminuir", "sol", "diminuir o brilho|diminuir brilho|menos brilho|abaixar o brilho|baixar o brilho|escurecer a tela|brilho"},
            {"som+", "Aumentar o volume", "Aumenta o som um pouco. Enter de novo aumenta mais", "Aumentar", "som", "aumentar o volume|aumentar volume|aumentar o som|mais volume|volume|som"},
            {"som-", "Diminuir o volume", "Abaixa o som um pouco. Enter de novo abaixa mais", "Diminuir", "som", "diminuir o volume|diminuir volume|diminuir o som|abaixar o som|abaixar o volume|baixar o volume|menos volume|volume|som"},
            {"mudo", "Ligar ou desligar o som", "Tira o som do computador, ou devolve", "Fazer", "mudo", "mudo|silenciar|tirar o som|desligar o som|ligar o som|sem som"},
            {"tema", "Trocar entre claro e escuro", "Muda a aparência da Athena inteira", "Trocar", "lua", "modo escuro|modo claro|tema escuro|tema claro|trocar o tema|escuro|claro"},
            {"noturna", "Luz noturna", "Cores mais quentes, para descansar a vista", "Ligar ou desligar", "lua", "luz noturna|luz azul|filtro de luz azul"},
            {"perturbe", "Não perturbe", "Guarda os avisos sem mostrar nem tocar", "Ligar ou desligar", "sino", "nao perturbe|silenciar avisos|silenciar notificacoes|modo foco|sem notificacoes"},
            {"bloquear", "Bloquear a tela", "Pede a senha para voltar", "Bloquear", "cadeado", "bloquear a tela|bloquear|trancar a tela|travar a tela"},
            {"suspender", "Suspender", "Dorme e volta rápido, com tudo aberto", "Suspender", "lua", "suspender|dormir|hibernar"},
            {"reiniciar", "Reiniciar", "Fecha tudo e liga de novo. Pergunta antes", "Reiniciar", "reinicia", "reiniciar|reiniciar o computador|reboot"},
            {"desligar", "Desligar", "Fecha tudo e desliga. Pergunta antes", "Desligar", "forca", "desligar|desligar o computador|desligar o pc"},
            {"sair", "Sair da conta", "Fecha tudo e volta para a tela de entrada. Pergunta antes", "Sair", "sair", "sair da conta|sair|trocar de usuario|encerrar a sessao|logout"},
            {"print", "Tirar um print", "Escolha o pedaço da tela para copiar e guardar", "Tirar", "print", "tirar um print|tirar print|print|captura de tela|capturar a tela|printscreen"},
            {"gravar", "Gravar a tela", "Grava um vídeo do que aparece na tela", "Gravar", "gravar", "gravar a tela|gravar tela|gravacao de tela"},
            {"lixeira", "Esvaziar a lixeira", "Apaga de vez o que está nela. Pergunta antes", "Esvaziar", "lixo", "esvaziar a lixeira|esvaziar lixeira|limpar a lixeira|limpar lixeira"},
            {"wifi", "Ligar ou desligar o Wi-Fi", "Liga ou desliga a rede sem fio", "Fazer", "wifi", "desligar o wi-fi|ligar o wi-fi|desligar o wifi|ligar o wifi|desligar wifi|ligar wifi"},
            {"bluetooth", "Ligar ou desligar o Bluetooth", "Liga ou desliga o Bluetooth", "Fazer", "bluetooth", "desligar o bluetooth|ligar o bluetooth|desligar bluetooth|ligar bluetooth"},
        };
        return a;
    }
    static void atalho(const char *componente, const char *nome)
    {
        QDBusConnection::sessionBus().send(QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/component/") + QLatin1String(componente), QStringLiteral("org.kde.kglobalaccel.Component"), QStringLiteral("invokeShortcut")) << QString::fromLatin1(nome));
    }
    static void perguntarSaida(const char *metodo)
    {
        QDBusConnection::sessionBus().send(QDBusMessage::createMethodCall(QStringLiteral("org.kde.LogoutPrompt"), QStringLiteral("/LogoutPrompt"), QStringLiteral("org.kde.LogoutPrompt"), QLatin1String(metodo)));
    }
    static void rodarSh(const QString &c) { QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), c}); }
    bool agir(const QString &a)
    {
        if (a == QLatin1String("brilho+")) { atalho("org_kde_powerdevil", "Increase Screen Brightness"); return false; }
        if (a == QLatin1String("brilho-")) { atalho("org_kde_powerdevil", "Decrease Screen Brightness"); return false; }
        if (a == QLatin1String("som+")) { atalho("kmix", "increase_volume"); return false; }
        if (a == QLatin1String("som-")) { atalho("kmix", "decrease_volume"); return false; }
        if (a == QLatin1String("mudo")) { atalho("kmix", "mute"); return false; }
        if (a == QLatin1String("tema") || a == QLatin1String("noturna") || a == QLatin1String("perturbe")) { Q_EMIT pedirAcao(a); return true; }
        if (a == QLatin1String("bloquear")) QDBusConnection::sessionBus().send(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"), QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("Lock")));
        else if (a == QLatin1String("suspender")) QDBusConnection::systemBus().send(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("Suspend")) << true);
        else if (a == QLatin1String("reiniciar")) perguntarSaida("promptReboot");
        else if (a == QLatin1String("desligar")) perguntarSaida("promptShutDown");
        else if (a == QLatin1String("sair")) perguntarSaida("promptLogout");
        else if (a == QLatin1String("print")) QTimer::singleShot(350, qApp, [] { QProcess::startDetached(QStringLiteral("athena-print"), {}); });
        else if (a == QLatin1String("gravar")) QTimer::singleShot(350, qApp, [] { KService::Ptr s = KService::serviceByDesktopName(QStringLiteral("athena-gravar-tela")); if (s) (new KIO::ApplicationLauncherJob(s))->start(); });
        else if (a == QLatin1String("lixeira")) QProcess::startDetached(QStringLiteral("athena-arquivos"), {QStringLiteral("trash:/")});
        else if (a == QLatin1String("wifi")) rodarSh(QStringLiteral("[ \"$(LC_ALL=C nmcli radio wifi)\" = enabled ] && nmcli radio wifi off || nmcli radio wifi on"));
        else if (a == QLatin1String("bluetooth")) rodarSh(QStringLiteral("LC_ALL=C timeout 5 bluetoothctl show | grep -q 'Powered: yes' && timeout 5 bluetoothctl power off || timeout 5 bluetoothctl power on"));
        return true;
    }

    void rodar()
    {
        const int g = ++m_geracao;
        const QString t = m_texto, n = Contas::semAcento(t);
        const QStringList partes = n.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (partes.isEmpty()) return;
        struct Achado { QVariantMap item; int nota; };
        QList<Achado> apps, paginas, fazer, seus;
        QVariantMap resposta; bool semCotacao = false;
        if (vale("contas")) {
            Contas::Resposta r = Contas::data(t, QDateTime::currentDateTime());
            if (!r) r = Contas::conversao(t);
            if (!r) if (const auto p = Contas::pedidoDeConversao(t); p && p->dinheiro) { lerTaxas(); r = Contas::cambio(*p, m_taxas, m_diaTaxas); semCotacao = !r; }
            if (!r) r = Contas::conta(t);
            if (r) { resposta = item("resposta", r.copia, r.titulo, r.tipo == QLatin1String("conta") ? QStringLiteral("Conta") : r.tipo == QLatin1String("conversao") ? QStringLiteral("Conversão") : r.tipo == QLatin1String("hora") ? QStringLiteral("Hora") : QStringLiteral("Data"), QStringLiteral("simbolo:") + r.tipo); resposta[QStringLiteral("sub")] = r.sub; if (r.tipo == QLatin1String("conta") || r.tipo == QLatin1String("conversao")) resposta[QStringLiteral("conta")] = QString(t).remove(QRegularExpression(QStringLiteral("[=?\\s]+$"))).trimmed(); }
            else if (semCotacao) {
                resposta = item("aviso", QStringLiteral("cotacao"), m_pedindo && !m_semRede ? QStringLiteral("Vendo a cotação de hoje…") : QStringLiteral("Sem internet para ver a cotação"), QStringLiteral("Conversão"), QStringLiteral("simbolo:conversao"));
                resposta[QStringLiteral("sub")] = QStringLiteral("O valor das moedas vem do Banco Central Europeu, uma vez por dia");
            }
        }
        for (const App &a : std::as_const(m_apps)) {
            int p = pontos(a.nome, partes, n);
            if (p < 40) p = qMin(38, pontos(a.resto, partes, n) >= 70 ? 38 : 0);
            if (p > 0) apps.append({item("app", a.s->storageId(), a.s->name(), QStringLiteral("App"), a.s->icon(), a.s->desktopEntryName()), p});
        }
        const QString nt = QString(n).remove(QLatin1Char('-')); const QStringList pt = nt.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        for (const Pagina &a : std::as_const(m_paginas)) if (int p = pontos(a.compara, pt, nt); p >= 70 || (n.size() >= 3 && !a.palavras.isEmpty() && pontos(a.compara + QLatin1Char(' ') + a.palavras, pt, nt) >= 70 && (p = 50))) { QVariantMap i = item("pagina", QStringLiteral("athena-configuracoes.desktop|") + a.id, a.nome, a.dentro.isEmpty() ? QStringLiteral("Configurações") : a.dentro, QString(), QStringLiteral("athena-configuracoes")); i[QStringLiteral("dentro")] = a.dentro; paginas.append({i, p}); }
        if (vale("acoes") && n.size() >= 3)
            for (const Acao &a : acoes()) {
                int p = 0;
                for (const QString &f : QString::fromUtf8(a.frases).split(QLatin1Char('|'))) { if (f == n) p = 100; else if (f.startsWith(n)) p = qMax(p, 80); else if (n.size() > 4 && pontos(f, partes, n) >= 70) p = qMax(p, 60); }
                if (p) { QVariantMap i = item("acao", QString::fromUtf8(a.id), QString::fromUtf8(a.titulo), QStringLiteral("Ação"), QStringLiteral("simbolo:") + QString::fromUtf8(a.icone)); i[QStringLiteral("sub")] = QString::fromUtf8(a.sub); i[QStringLiteral("botao")] = QString::fromUtf8(a.botao); fazer.append({i, p}); }
            }
        for (const Nota &a : std::as_const(m_notas)) {
            const int p = qMax(pontos(Contas::semAcento(a.titulo), partes, n), n.size() >= 3 && pontos(a.compara, partes, n) >= 70 ? 30 : 0);
            if (p > 0) { QVariantMap i = item("nota", a.caminho, a.titulo, QStringLiteral("Notas"), QString(), appDe({QStringLiteral("athena-notas"), QStringLiteral("org.kde.marknote"), QStringLiteral("org.kde.knotes")})); i[QStringLiteral("trecho")] = a.trecho; seus.append({i, p}); }
        }
        const QDateTime agora = QDateTime::currentDateTime();
        for (const Evento &e : std::as_const(m_agenda)) if (const int p = pontos(e.compara, partes, n); p > 0) {
            const qint64 d = agora.date().daysTo(e.quando.date());
            const QString quando = d == 0 ? QStringLiteral("Hoje") : d == 1 ? QStringLiteral("Amanhã") : d > 1 && d < 7 ? Contas::maiuscula(Contas::br().toString(e.quando.date(), QStringLiteral("dddd")).section(QLatin1Char('-'), 0, 0)) : Contas::br().toString(e.quando.date(), QStringLiteral("d 'de' MMM"));
            QVariantMap i = item("evento", e.id, e.titulo, quando, QString(), appDe({QStringLiteral("athena-calendario"), QStringLiteral("org.kde.merkuro.calendar")}));
            i[QStringLiteral("quando")] = Contas::porExtenso(e.quando.date()) + (e.diaTodo ? QString() : QStringLiteral(", %1").arg(e.quando.toString(Hora::formato())));
            seus.append({i, d >= 0 ? p + 5 : p - 25});
        }
        const auto ordena = [](QList<Achado> &l, int max) { std::stable_sort(l.begin(), l.end(), [](const Achado &a, const Achado &b) { return a.nota > b.nota; }); if (l.size() > max) l.resize(max); };
        ordena(apps, 6); ordena(paginas, 4); ordena(fazer, 4); ordena(seus, 5);

        const auto lista = m_arquivos;
        const QByteArray nb = n.toUtf8(); const QList<QByteArray> pb = nb.split(' ');
        auto entregar = [this, g, t, resposta, apps, paginas, fazer, seus](const QList<Achado> &arqs) {
            if (g != m_geracao) return;
            // a melhor resposta: a conta ou a data, o app de nome igual, a ação pedida, ou o arquivo mais parecido
            QVariantMap melhor = resposta; int nota = resposta.isEmpty() ? 0 : 1000;
            const auto tenta = [&](const QList<Achado> &l, int extra) { if (!l.isEmpty() && l[0].nota + extra > nota) { nota = l[0].nota + extra; melhor = l[0].item; } };
            tenta(apps, 30); tenta(paginas, 12); tenta(fazer, 15); tenta(arqs, 10); tenta(seus, 5);
            QVariantList r;
            const auto secao = [&](const QString &titulo, const QList<Achado> &l) {
                QVariantList i;
                for (const Achado &a : l) if (a.item.value(QStringLiteral("chave")) != melhor.value(QStringLiteral("chave")) || a.item.value(QStringLiteral("tipo")) != melhor.value(QStringLiteral("tipo"))) i << a.item;
                if (!i.isEmpty()) r << QVariantMap{{QStringLiteral("titulo"), titulo}, {QStringLiteral("itens"), i}};
            };
            if (!melhor.isEmpty()) r << QVariantMap{{QStringLiteral("titulo"), QStringLiteral("Melhor resposta")}, {QStringLiteral("itens"), QVariantList{melhor}}};
            secao(QStringLiteral("Apps"), apps);
            secao(QStringLiteral("Arquivos"), arqs);
            secao(QStringLiteral("Nos seus apps"), seus);
            secao(QStringLiteral("Configurações"), paginas);
            secao(QStringLiteral("Ações"), fazer);
            if (vale("internet")) {
                const QString nav = navegador();
                static const QRegularExpression site(QStringLiteral("^(https?://)?([a-z0-9-]+\\.)+[a-z]{2,}(/\\S*)?$"), QRegularExpression::CaseInsensitiveOption);
                QVariantList i;
                if (site.match(t).hasMatch()) { QVariantMap x = item("internet", QUrl::fromUserInput(t).toString(QUrl::FullyEncoded), QStringLiteral("Abrir %1").arg(t), QString(), QStringLiteral("simbolo:site")); x[QStringLiteral("site")] = true; i << x; }
                i << item("internet", enderecoDeBusca(t), QStringLiteral("Buscar “%1” no %2").arg(t, nav), QString(), QStringLiteral("simbolo:busca"));
                r << QVariantMap{{QStringLiteral("titulo"), QStringLiteral("Na internet")}, {QStringLiteral("itens"), i}};
            }
            m_secoes = r; m_resultadoDe = t;
            Q_EMIT mudou();
        };
        if (!lista || n.size() < 2) { entregar({}); return; }
        m_fila.start([this, lista, nb, pb, entregar, g] {
            struct Mais { int nota; const ListaDeArquivos::Item *i; qint64 quando; };
            std::vector<Mais> v;
            for (const auto &i : lista->itens) {
                if (g != m_geracao) return;
                int nota = 0;
                if (i.nome.startsWith(nb)) nota = i.nome.size() == nb.size() ? 98 : 88;
                else {
                    nota = 100;
                    for (const QByteArray &p : pb) {
                        int m = 0;
                        for (qsizetype k = i.nome.indexOf(p); k >= 0; k = i.nome.indexOf(p, k + 1)) { const uchar a = k ? uchar(i.nome[k - 1]) : ' '; m = qMax(m, !(std::isalnum(a) || a >= 0x80) ? 70 : p.size() >= 3 ? 40 : 0); if (m == 70) break; }
                        nota = qMin(nota, m); if (!nota) break;
                    }
                }
                if (nota) v.push_back({nota * 100 - int(qMin<qsizetype>(i.nome.size(), 90)), &i, 0});
                if (v.size() > 20000) break;
            }
            const size_t q = std::min<size_t>(v.size(), 150);
            std::partial_sort(v.begin(), v.begin() + q, v.end(), [](const Mais &a, const Mais &b) { return a.nota > b.nota; });
            v.resize(q);
            const qint64 agora = QDateTime::currentSecsSinceEpoch();
            for (Mais &m : v) { struct stat s; m.quando = stat(m.i->caminho.constData(), &s) == 0 ? s.st_mtime : -1; if (m.quando > 0) { const qint64 d = (agora - m.quando) / 86400; m.nota += d < 7 ? 500 : d < 60 ? 250 : 0; } }
            v.erase(std::remove_if(v.begin(), v.end(), [](const Mais &m) { return m.quando < 0; }), v.end());
            std::sort(v.begin(), v.end(), [](const Mais &a, const Mais &b) { return a.nota > b.nota; });
            QList<Achado> r; QMimeDatabase db;
            for (size_t k = 0; k < v.size() && k < 12; ++k) {
                const QString c = QFile::decodeName(v[k].i->caminho); const QFileInfo f(c);
                const QMimeType m = db.mimeTypeForFile(f, f.isDir() ? QMimeDatabase::MatchDefault : QMimeDatabase::MatchExtension);
                const bool foto = m.name().startsWith(QLatin1String("image/")) && f.size() < 60 * 1024 * 1024;
                r.append({item("arquivo", c, f.fileName(), k == 0 && foto ? QStringLiteral("Foto") : nomeDaPasta(f.absolutePath()), KIO::iconNameForUrl(QUrl::fromLocalFile(c)), QString(), foto ? QUrl::fromLocalFile(c).toString(QUrl::FullyEncoded) : QString()), v[k].nota / 100});
            }
            QMetaObject::invokeMethod(this, [entregar, r] { entregar(r); }, Qt::QueuedConnection);
        });
    }
    static QString appDe(const QStringList &ids) { for (const QString &i : ids) if (KService::serviceByDesktopName(i)) return i; return ids.first(); }
    static QString navegador()
    {
        const KService::Ptr s = KApplicationTrader::preferredService(QStringLiteral("x-scheme-handler/https"));
        return s ? s->name() : QStringLiteral("Navegador");
    }
    static QString enderecoDeBusca(const QString &t)
    {
        const QString b = grupo().readEntry("buscador", QStringLiteral("google"));
        const QString base = b == QLatin1String("duckduckgo") ? QStringLiteral("https://duckduckgo.com/?q=") : b == QLatin1String("bing") ? QStringLiteral("https://www.bing.com/search?q=") : b == QLatin1String("brave") ? QStringLiteral("https://search.brave.com/search?q=") : QStringLiteral("https://www.google.com/search?q=");
        return base + QString::fromLatin1(QUrl::toPercentEncoding(t));
    }

    // cotação do dia (Banco Central Europeu): guardada, e pedida de novo depois de 12 horas
    static QString arquivoTaxas() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/cambio.xml"); }
    bool entenderTaxas(const QByteArray &x)
    {
        QXmlStreamReader r(x); QHash<QString, double> t; QDate d;
        while (!r.atEnd()) if (r.readNext() == QXmlStreamReader::StartElement && r.name() == QLatin1String("Cube")) {
            if (r.attributes().hasAttribute(QLatin1String("time"))) d = QDate::fromString(r.attributes().value(QLatin1String("time")).toString(), Qt::ISODate);
            if (r.attributes().hasAttribute(QLatin1String("currency"))) t.insert(r.attributes().value(QLatin1String("currency")).toString(), r.attributes().value(QLatin1String("rate")).toDouble());
        }
        if (t.size() < 5 || !d.isValid()) return false;
        m_taxas = t; m_diaTaxas = d;
        return true;
    }
    void lerTaxas()
    {
        const QFileInfo f(arquivoTaxas());
        if (m_taxas.isEmpty() && f.exists()) { QFile a(f.filePath()); if (a.open(QIODevice::ReadOnly) && a.isOpen()) entenderTaxas(a.readAll()); }
        if (m_pedindo || (f.exists() && !m_taxas.isEmpty() && f.lastModified().secsTo(QDateTime::currentDateTime()) < 12 * 3600)) return;
        m_pedindo = true;
        auto *rede = new QNetworkAccessManager(this);
        QNetworkRequest q(QUrl(QStringLiteral("https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml"))); q.setTransferTimeout(8000);
        QNetworkReply *r = rede->get(q);
        connect(r, &QNetworkReply::finished, this, [this, r, rede] {
            const QByteArray x = r->readAll();
            m_semRede = !(r->error() == QNetworkReply::NoError && entenderTaxas(x));
            if (m_semRede) { if (!m_texto.isEmpty() && m_taxas.isEmpty()) rodar(); }
            else {
                QDir().mkpath(QFileInfo(arquivoTaxas()).absolutePath());
                QSaveFile a(arquivoTaxas()); if (a.open(QIODevice::WriteOnly)) { a.write(x); a.commit(); }
                if (!m_texto.isEmpty()) rodar();
            }
            r->deleteLater(); rede->deleteLater();
            QTimer::singleShot(30000, this, [this] { m_pedindo = false; });     // sem internet: não insiste a cada letra
        });
    }

    struct Pagina { QString id, nome, compara, palavras, dentro; };
    QList<App> m_apps; QList<Pagina> m_paginas; QList<Nota> m_notas; QList<Evento> m_agenda;
    std::shared_ptr<ListaDeArquivos> m_arquivos;
    std::atomic<int> m_vale{0}, m_geracao{0};
    QThreadPool m_fila;
    QString m_texto, m_resultadoDe; QVariantList m_secoes; QTimer m_adiar, m_soltar;
    QHash<QString, double> m_taxas; QDate m_diaTaxas; bool m_pedindo = false, m_semRede = false;
};
