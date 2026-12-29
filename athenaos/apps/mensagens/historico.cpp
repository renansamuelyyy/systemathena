#include "historico.h"
#include "../comum/hora.h"
#include <algorithm>
#include <KConfigGroup>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

namespace
{
QString pasta() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena"); }
QString arquivoHistorico() { return pasta() + QStringLiteral("/avisos.jsonl"); }
QString arquivoEstado() { return pasta() + QStringLiteral("/avisos-lidos.json"); }

// cor do quadradinho com a inicial (sites e apps do celular não têm ícone no computador)
QString corDe(const QString &nome)
{
    static const QHash<QString, QString> marcas = {
        {QStringLiteral("instagram"), QStringLiteral("#D6336C")}, {QStringLiteral("whatsapp"), QStringLiteral("#25A55F")},
        {QStringLiteral("spotify"), QStringLiteral("#2FA84F")}, {QStringLiteral("telegram"), QStringLiteral("#2AABEE")},
        {QStringLiteral("youtube"), QStringLiteral("#FF0033")}, {QStringLiteral("gmail"), QStringLiteral("#EA4335")},
        {QStringLiteral("discord"), QStringLiteral("#5865F2")}, {QStringLiteral("x"), QStringLiteral("#1C1F26")},
        {QStringLiteral("facebook"), QStringLiteral("#1877F2")}, {QStringLiteral("messenger"), QStringLiteral("#0084FF")},
        {QStringLiteral("tiktok"), QStringLiteral("#1C1F26")}, {QStringLiteral("linkedin"), QStringLiteral("#0A66C2")},
        {QStringLiteral("netflix"), QStringLiteral("#E50914")}, {QStringLiteral("twitch"), QStringLiteral("#9146FF")},
        {QStringLiteral("reddit"), QStringLiteral("#FF4500")}, {QStringLiteral("github"), QStringLiteral("#24292F")},
        {QStringLiteral("outlook"), QStringLiteral("#0F6CBD")}, {QStringLiteral("teams"), QStringLiteral("#5B5FC7")},
        {QStringLiteral("mensagens"), QStringLiteral("#34C759")}, {QStringLiteral("telefone"), QStringLiteral("#34C759")}};
    const QString k = nome.toLower();
    for (auto it = marcas.cbegin(); it != marcas.cend(); ++it)
        if (k == it.key() || (it.key().size() > 2 && k.contains(it.key()))) return it.value();
    static const QStringList paleta = {QStringLiteral("#0A84FF"), QStringLiteral("#5E5CE6"), QStringLiteral("#FF9F0A"), QStringLiteral("#30B0C7"),
                                       QStringLiteral("#FF375F"), QStringLiteral("#34C759"), QStringLiteral("#AF52DE"), QStringLiteral("#FF6B35")};
    return paleta[int(qHash(k) % uint(paleta.size()))];
}

QString inicial(const QString &nome)
{
    for (const QChar c : nome)
        if (c.isLetterOrNumber()) return QString(c.toUpper());
    return QStringLiteral("?");
}

QString semAcento(QString s)
{
    s = s.normalized(QString::NormalizationForm_D);
    QString r;
    for (const QChar c : std::as_const(s))
        if (c.category() != QChar::Mark_NonSpacing) r.append(c.toLower());
    return r;
}
}

Historico::Historico(QObject *pai)
    : QObject(pai)
    , m_avisosrc(KSharedConfig::openConfig(QStringLiteral("athena-avisosrc"), KConfig::SimpleConfig))
    , m_plasma(KSharedConfig::openConfig(QStringLiteral("plasmanotifyrc")))
{
    QDir().mkpath(pasta());
    m_atrasar.setSingleShot(true);
    m_atrasar.setInterval(120);
    connect(&m_atrasar, &QTimer::timeout, this, [this] { carregar(); montar(); });
    // o arquivo é reescrito (rotação) ou só cresce: vigia o arquivo e a pasta
    m_vigiaArquivo.addPath(pasta());
    if (QFile::exists(arquivoHistorico())) m_vigiaArquivo.addPath(arquivoHistorico());
    auto mexeu = [this] {
        if (!m_vigiaArquivo.files().contains(arquivoHistorico()) && QFile::exists(arquivoHistorico())) m_vigiaArquivo.addPath(arquivoHistorico());
        m_atrasar.start();
    };
    connect(&m_vigiaArquivo, &QFileSystemWatcher::fileChanged, this, mexeu);
    connect(&m_vigiaArquivo, &QFileSystemWatcher::directoryChanged, this, mexeu);
    // "agora", "há 2 min": atualiza a cada minuto
    m_minuto.setInterval(60 * 1000);
    connect(&m_minuto, &QTimer::timeout, this, [this] { montar(); Q_EMIT naoPerturbeMudou(); });
    m_minuto.start();

    m_vigiaAvisos = KConfigWatcher::create(m_avisosrc);
    connect(m_vigiaAvisos.data(), &KConfigWatcher::configChanged, this, [this] { m_avisosrc->reparseConfiguration(); montar(); });
    m_vigiaPlasma = KConfigWatcher::create(m_plasma);
    connect(m_vigiaPlasma.data(), &KConfigWatcher::configChanged, this, [this] { m_plasma->reparseConfiguration(); Q_EMIT naoPerturbeMudou(); });

    lerEstado();
    carregar();
    montar();
}

void Historico::carregar()
{
    m_todos.clear();
    QFile f(arquivoHistorico());
    if (!f.open(QIODevice::ReadOnly)) return;
    const QList<QByteArray> linhas = f.readAll().split('\n');
    for (auto it = linhas.crbegin(); it != linhas.crend(); ++it) {
        if (it->isEmpty()) continue;
        const QJsonObject o = QJsonDocument::fromJson(*it).object();
        if (o.isEmpty()) continue;
        m_todos.append(o.toVariantMap());
    }
    // do mais novo para o mais velho pela hora (o arquivo quase sempre já está em ordem)
    std::stable_sort(m_todos.begin(), m_todos.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return a.value(QStringLiteral("t")).toDouble() > b.value(QStringLiteral("t")).toDouble();
    });
}

void Historico::lerEstado()
{
    QFile f(arquivoEstado());
    if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    m_lidoAte = qint64(o.value(QStringLiteral("lidoAte")).toDouble());
    auto conjunto = [&o](const char *k) {
        QSet<QString> s;
        for (const auto &v : o.value(QLatin1String(k)).toArray()) s.insert(v.toString());
        return s;
    };
    m_lidos = conjunto("lidos");
    m_naoLidos = conjunto("naoLidos");
    m_apagados = conjunto("apagados");
}

void Historico::gravarEstado()
{
    // só guarda os ids que ainda existem no histórico
    QSet<QString> existem;
    for (const QVariantMap &a : std::as_const(m_todos)) existem.insert(a.value(QStringLiteral("id")).toString());
    auto lista = [&existem](const QSet<QString> &s) {
        QJsonArray r;
        for (const QString &id : s)
            if (existem.contains(id)) r.append(id);
        return r;
    };
    QJsonObject o{{QStringLiteral("lidoAte"), double(m_lidoAte)}, {QStringLiteral("lidos"), lista(m_lidos)},
                  {QStringLiteral("naoLidos"), lista(m_naoLidos)}, {QStringLiteral("apagados"), lista(m_apagados)}};
    QSaveFile s(arquivoEstado());
    if (s.open(QIODevice::WriteOnly)) { s.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); s.commit(); }
}

bool Historico::lido(const QVariantMap &a) const
{
    const QString id = a.value(QStringLiteral("id")).toString();
    if (m_naoLidos.contains(id)) return false;
    return m_lidos.contains(id) || qint64(a.value(QStringLiteral("t")).toDouble()) <= m_lidoAte;
}

QVariantMap Historico::escolhas(const QString &chave) const
{
    const QJsonObject o = QJsonDocument::fromJson(m_avisosrc->group(QStringLiteral("Apps")).readEntry("Lista", QString()).toUtf8()).object();
    return o.value(chave).toObject().toVariantMap();
}

void Historico::setFiltro(const QString &f)
{
    if (f == m_filtro) return;
    m_filtro = f;
    montar();
}

void Historico::setBusca(const QString &b)
{
    if (b == m_busca) return;
    m_busca = b;
    montar();
}

void Historico::montar()
{
    const QDateTime agora = QDateTime::currentDateTime();
    const qint64 agoraMs = agora.toMSecsSinceEpoch();
    const QDate hoje = agora.date();
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    const QStringList termos = semAcento(m_busca).split(QLatin1Char(' '), Qt::SkipEmptyParts);

    struct Fonte { QString chave, cat, nome, icone; bool temIcone; int n = 0; qint64 ultimo = 0; QString grupo; };
    QHash<QString, Fonte> fontes;
    int todas = 0, naoLidas = 0, deHoje = 0;
    QVariantList grupos;
    QVariantMap grupoAtual;
    QVariantList itens;
    QString tituloAtual;
    m_naoLidasNoFiltro = 0;
    m_totalNoFiltro = 0;

    auto fecharGrupo = [&] {
        if (!itens.isEmpty()) grupos.append(QVariantMap{{QStringLiteral("titulo"), tituloAtual}, {QStringLiteral("itens"), itens}});
        itens.clear();
    };

    for (const QVariantMap &a : std::as_const(m_todos)) {
        const QString id = a.value(QStringLiteral("id")).toString();
        if (m_apagados.contains(id)) continue;
        const qint64 t = qint64(a.value(QStringLiteral("t")).toDouble());
        const QDateTime quando = QDateTime::fromMSecsSinceEpoch(t);
        const QString chave = a.value(QStringLiteral("chave")).toString();
        const QString cat = a.value(QStringLiteral("cat")).toString();
        const QString nome = a.value(QStringLiteral("nome")).toString();
        // na lateral, um item por app (pelo nome que aparece), mesmo que ele tenha mandado avisos de jeitos diferentes
        const QString grupoChave = cat + QLatin1Char(':') + nome.toLower();
        const QString icone = a.value(QStringLiteral("icone")).toString();
        const bool ehLido = lido(a);
        const bool ehHoje = quando.date() == hoje;

        ++todas;
        if (!ehLido) ++naoLidas;
        if (ehHoje) ++deHoje;
        Fonte &f = fontes[grupoChave];
        if (f.chave.isEmpty()) {
            f.chave = chave; f.cat = cat; f.nome = nome; f.icone = icone;
            f.temIcone = cat == QLatin1String("app") && !icone.isEmpty() && (QIcon::hasThemeIcon(icone) || icone.startsWith(QLatin1Char('/')));
        }
        ++f.n;
        f.grupo = grupoChave;
        f.ultimo = std::max(f.ultimo, t);

        // filtro da lateral e busca
        if (m_filtro == QLatin1String("naolidas") ? ehLido : m_filtro == QLatin1String("hoje") ? !ehHoje
            : (m_filtro != QLatin1String("todas") && m_filtro != grupoChave))
            continue;
        const QString titulo = a.value(QStringLiteral("titulo")).toString(), texto = a.value(QStringLiteral("texto")).toString();
        if (!termos.isEmpty()) {
            const QString alvo = semAcento(nome + QLatin1Char(' ') + titulo + QLatin1Char(' ') + texto);
            bool ok = true;
            for (const QString &x : termos) ok = ok && alvo.contains(x);
            if (!ok) continue;
        }
        ++m_totalNoFiltro;
        if (!ehLido) ++m_naoLidasNoFiltro;

        const qint64 idade = agoraMs - t;
        QString grupo, rotulo;
        if (idade < 15 * 60 * 1000) {
            grupo = QStringLiteral("Agora");
            rotulo = idade < 60 * 1000 ? QStringLiteral("agora") : QStringLiteral("há %1 min").arg(idade / 60000);
        } else {
            rotulo = quando.toString(Hora::formato());
            const qint64 dias = quando.date().daysTo(hoje);
            if (dias == 0) grupo = QStringLiteral("Hoje");
            else if (dias == 1) grupo = QStringLiteral("Ontem");
            else if (dias < 7) { grupo = br.dayName(quando.date().dayOfWeek(), QLocale::LongFormat); grupo[0] = grupo[0].toUpper(); }
            else grupo = br.toString(quando.date(), quando.date().year() == hoje.year() ? QStringLiteral("d 'de' MMMM") : QStringLiteral("d 'de' MMMM 'de' yyyy"));
        }
        if (grupo != tituloAtual) { fecharGrupo(); tituloAtual = grupo; }
        itens.append(QVariantMap{
            {QStringLiteral("id"), id}, {QStringLiteral("chave"), chave}, {QStringLiteral("cat"), cat}, {QStringLiteral("nome"), nome},
            {QStringLiteral("icone"), f.temIcone ? icone : QString()}, {QStringLiteral("letra"), inicial(nome)}, {QStringLiteral("cor"), corDe(nome)},
            {QStringLiteral("titulo"), titulo.isEmpty() ? texto : titulo}, {QStringLiteral("texto"), titulo.isEmpty() ? QString() : texto},
            {QStringLiteral("quando"), rotulo}, {QStringLiteral("lido"), ehLido},
            {QStringLiteral("origem"), cat == QLatin1String("celular") ? QStringLiteral("do celular") : cat == QLatin1String("site") ? QStringLiteral("do navegador") : QString()},
            {QStringLiteral("forte"), !ehLido}});
    }
    fecharGrupo();
    m_grupos = grupos;

    // lateral: apps, sites e celular, do mais recente para o mais antigo
    QList<Fonte> l = fontes.values();
    std::sort(l.begin(), l.end(), [](const Fonte &a, const Fonte &b) { return a.ultimo > b.ultimo; });
    QVariantList apps, sites, celular;
    for (const Fonte &f : std::as_const(l)) {
        const QVariantMap m{{QStringLiteral("chave"), f.grupo}, {QStringLiteral("nome"), f.nome}, {QStringLiteral("icone"), f.temIcone ? f.icone : QString()},
                            {QStringLiteral("letra"), inicial(f.nome)}, {QStringLiteral("cor"), corDe(f.nome)}, {QStringLiteral("n"), f.n}};
        (f.cat == QLatin1String("site") ? sites : f.cat == QLatin1String("celular") ? celular : apps).append(m);
    }
    m_lateral = {{QStringLiteral("todas"), todas}, {QStringLiteral("naoLidas"), naoLidas}, {QStringLiteral("hoje"), deHoje},
                 {QStringLiteral("apps"), apps}, {QStringLiteral("sites"), sites}, {QStringLiteral("celular"), celular}};

    // o app escolhido na lateral (cabeçalho e cartão de escolhas)
    m_atual.clear();
    if (fontes.contains(m_filtro)) {
        const Fonte &f = fontes[m_filtro];
        const QVariantMap e = escolhas(f.chave);
        const qint64 pausa = qint64(e.value(QStringLiteral("pausadoAte")).toDouble());
        QString pausadoAte;
        if (pausa > agoraMs) {
            const QDateTime p = QDateTime::fromMSecsSinceEpoch(pausa);
            pausadoAte = p.date() == hoje ? p.toString(Hora::formato()) : QStringLiteral("amanhã, ") + p.toString(Hora::formato());
        }
        m_atual = {{QStringLiteral("chave"), f.chave}, {QStringLiteral("cat"), f.cat}, {QStringLiteral("nome"), f.nome},
                   {QStringLiteral("icone"), f.temIcone ? f.icone : QString()}, {QStringLiteral("letra"), inicial(f.nome)},
                   {QStringLiteral("cor"), corDe(f.nome)}, {QStringLiteral("n"), f.n},
                   {QStringLiteral("ligado"), !e.value(QStringLiteral("desligado")).toBool()},
                   {QStringLiteral("naTela"), !e.value(QStringLiteral("semTela")).toBool()},
                   {QStringLiteral("pausadoAte"), pausadoAte}};
    }
    Q_EMIT mudou();
}

void Historico::abrir(const QString &id)
{
    for (const QVariantMap &a : std::as_const(m_todos)) {
        if (a.value(QStringLiteral("id")).toString() != id) continue;
        marcar(id, true);
        const QString cat = a.value(QStringLiteral("cat")).toString();
        // o aviso fala de arquivos que ainda estão lá: mostra eles, escolhidos, na pasta
        QStringList arqs; for (const QString &f : a.value(QStringLiteral("arquivos")).toStringList()) if (QFileInfo::exists(f)) arqs << f;
        if (!arqs.isEmpty()) { QProcess::startDetached(QStringLiteral("athena-arquivos"), QStringList{QStringLiteral("--selecionar"), QStringLiteral("--")} + arqs); return; }
        // aviso antigo de arquivo recebido (sem a lista): a pasta onde eles ficam
        if (a.value(QStringLiteral("entrada")).toString() == QLatin1String("athena-bluetooth") && a.value(QStringLiteral("titulo")).toString().contains(QLatin1String("recebid"))) { QProcess::startDetached(QStringLiteral("athena-arquivos"), {QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)}); return; }
        if (const QString p = a.value(QStringLiteral("abre")).toString(); !p.isEmpty()) { QProcess::startDetached(QStringLiteral("athena-configuracoes"), {QStringLiteral("--pagina"), p}); return; }
        if (cat == QLatin1String("site")) {
            QDesktopServices::openUrl(QUrl(QStringLiteral("https://") + a.value(QStringLiteral("chave")).toString().mid(5)));
        } else if (cat == QLatin1String("app")) {
            // abre o app pelo atalho dele (o kioclient faz isso fora daqui: o Mensagens não carrega o KIO)
            const QString entrada = a.value(QStringLiteral("entrada")).toString();
            const QString atalho = entrada.isEmpty() ? QString() : QStandardPaths::locate(QStandardPaths::ApplicationsLocation, entrada + QStringLiteral(".desktop"));
            if (!atalho.isEmpty()) QProcess::startDetached(QStringLiteral("kioclient"), {QStringLiteral("exec"), atalho});
        }
        return;
    }
}

void Historico::marcar(const QString &id, bool lidoAgora)
{
    if (lidoAgora) { m_naoLidos.remove(id); m_lidos.insert(id); }
    else { m_lidos.remove(id); m_naoLidos.insert(id); }
    gravarEstado();
    montar();
}

void Historico::marcarTudoComoLido()
{
    if (m_filtro == QLatin1String("todas") && m_busca.isEmpty()) {
        m_lidoAte = QDateTime::currentMSecsSinceEpoch();
        m_lidos.clear();
        m_naoLidos.clear();
    } else {
        for (const QVariant &g : std::as_const(m_grupos))
            for (const QVariant &i : g.toMap().value(QStringLiteral("itens")).toList()) {
                const QString id = i.toMap().value(QStringLiteral("id")).toString();
                m_naoLidos.remove(id);
                m_lidos.insert(id);
            }
    }
    gravarEstado();
    montar();
}

void Historico::apagar(const QString &id)
{
    m_apagados.insert(id);
    gravarEstado();
    montar();
}

bool Historico::naoPerturbe() const
{
    const QDateTime ate = m_plasma->group(QStringLiteral("DoNotDisturb")).readEntry("Until", QDateTime());
    return ate.isValid() && ate > QDateTime::currentDateTime();
}

QString Historico::naoPerturbeAte() const
{
    if (!naoPerturbe()) return {};
    const QDateTime ate = m_plasma->group(QStringLiteral("DoNotDisturb")).readEntry("Until", QDateTime());
    const QDateTime agora = QDateTime::currentDateTime();
    if (agora.secsTo(ate) > 2 * 24 * 3600) return {};   // "até desligar"
    if (ate.date() == agora.date()) return ate.toString(Hora::formato());
    if (ate.date() == agora.date().addDays(1)) return QStringLiteral("amanhã, ") + ate.toString(Hora::formato());
    return QLocale(QLocale::Portuguese, QLocale::Brazil).toString(ate, QStringLiteral("d/MM, ") + Hora::formato());
}

void Historico::definirNaoPerturbe(bool ligado)
{
    KConfigGroup g = m_plasma->group(QStringLiteral("DoNotDisturb"));
    if (ligado) g.writeEntry("Until", QDateTime::currentDateTime().addYears(1), KConfig::Notify);   // "até desligar", como a Central
    else g.deleteEntry("Until", KConfig::Notify);
    m_plasma->sync();
    Q_EMIT naoPerturbeMudou();
}

void Historico::definirEscolha(const QString &chave, const QString &campo, const QVariant &valor)
{
    KConfigGroup g = m_avisosrc->group(QStringLiteral("Apps"));
    QJsonObject todos = QJsonDocument::fromJson(g.readEntry("Lista", QString()).toUtf8()).object();
    QJsonObject e = todos.value(chave).toObject();
    if (!valor.isValid() || valor.isNull() || (valor.typeId() == QMetaType::Bool && !valor.toBool()) || (valor.typeId() == QMetaType::Double && valor.toDouble() == 0))
        e.remove(campo);
    else e.insert(campo, QJsonValue::fromVariant(valor));
    if (e.isEmpty()) todos.remove(chave);
    else todos.insert(chave, e);
    g.writeEntry("Lista", QString::fromUtf8(QJsonDocument(todos).toJson(QJsonDocument::Compact)), KConfig::Notify);
    m_avisosrc->sync();
    montar();
}

void Historico::pausar(const QString &chave, const QString &ate)
{
    const QDateTime agora = QDateTime::currentDateTime();
    double fim = 0;
    if (ate == QLatin1String("1h")) fim = double(agora.addSecs(3600).toMSecsSinceEpoch());
    else if (ate == QLatin1String("amanha")) fim = double(QDateTime(agora.date().addDays(1), QTime(8, 0)).toMSecsSinceEpoch());
    definirEscolha(chave, QStringLiteral("pausadoAte"), fim);
    // quando a pausa vence, a lateral e o cartão voltam ao normal sozinhos
    if (fim > 0) QTimer::singleShot(int(std::min<double>(fim - double(agora.toMSecsSinceEpoch()) + 500, 24.0 * 3600 * 1000)), this, [this] { montar(); });
}
