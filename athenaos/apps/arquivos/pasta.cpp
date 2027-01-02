#include "../comum/tamanho.h"
#include "tipos.h"
#include <QUrl>
#include "pasta.h"
#include "../comum/hora.h"
#include "etiquetas.h"

#include "../comum/nuvens.h"
#include <KIO/Job>
#include <QtConcurrent>
#include <QDir>
#include <QLocale>
#include <QMimeDatabase>
#include <QStandardPaths>
#include <QRegularExpression>
#include <QStorageInfo>
#include <algorithm>

namespace
{
const QLocale BR(QLocale::Portuguese, QLocale::Brazil);

QString casa() { return QDir::homePath(); }

QString nomeDoLugar(const QUrl &u)
{
    const QString s = u.scheme();
    if (s == QLatin1String("trash")) return QStringLiteral("Lixeira");
    if (s == QLatin1String("computador")) return QStringLiteral("Este computador");
    if (s == QLatin1String("recentlyused")) return QStringLiteral("Recentes");
    if (s == QLatin1String("desktop")) return QStringLiteral("Área de trabalho");
    if (s == QLatin1String("filenamesearch") || s == QLatin1String("baloosearch")) return QStringLiteral("Resultados da busca");
    if (s == QLatin1String("etiqueta")) return u.path().mid(1);
    if (s == QLatin1String("tags")) return u.path().section(QLatin1Char('/'), -1, -1, QString::SectionSkipEmpty);
    if (u.isLocalFile()) {
        const QString p = QDir::cleanPath(u.toLocalFile());
        if (p == QLatin1String("/")) return QStringLiteral("Arquivos do sistema");
        if (p == casa()) return QStringLiteral("Pasta pessoal");
        return p.section(QLatin1Char('/'), -1);
    }
    if (const QVariantMap n = Nuvens::de(u); !n.isEmpty() && QUrl(n.value(QStringLiteral("url")).toUrl()).path().chopped(1) == QDir::cleanPath(u.path())) return n.value(QStringLiteral("nome")).toString();
    const QString f = u.adjusted(QUrl::StripTrailingSlash).fileName();
    return f.isEmpty() ? u.toDisplayString() : f;
}
}

Pasta::Pasta(QObject *pai) : QAbstractListModel(pai)
{
    m_collator.setNumericMode(true);
    m_collator.setCaseSensitivity(Qt::CaseInsensitive);
    m_lister.setShowHiddenFiles(true);     // os ocultos são filtrados aqui (mostrar/esconder sem listar de novo)
    m_lister.setDelayedMimeTypes(true);    // tipo pelo nome: rápido; o conteúdo só é lido quando precisa
    m_lister.setAutoUpdate(true);

    m_adiar.setSingleShot(true);
    m_adiar.setInterval(0);
    connect(&m_adiar, &QTimer::timeout, this, &Pasta::remontar);

    m_lister.setAutoErrorHandlingEnabled(false);       // o erro é escrito no meio da pasta; a caixinha do KDE derrubava as janelas Abrir e Salvar
    connect(&m_lister, &KCoreDirLister::started, this, [this] { m_carregando = true; Q_EMIT carregandoMudou(); });
    connect(&m_lister, &KCoreDirLister::completed, this, [this] {
        m_carregando = false; Q_EMIT carregandoMudou();
        remontar(); atualizarEspaco(); Q_EMIT listado();
    });
    connect(&m_lister, &KCoreDirLister::canceled, this, [this] { m_carregando = false; Q_EMIT carregandoMudou(); });
    connect(&m_lister, &KCoreDirLister::clear, this, [this] { m_todos.clear(); m_adiar.start(); });
    connect(&m_lister, &KCoreDirLister::itemsAdded, this, [this](const QUrl &, const KFileItemList &l) {
        m_todos.append(l); m_adiar.start();
    });
    connect(&m_lister, &KCoreDirLister::itemsDeleted, this, [this](const KFileItemList &l) {
        for (const KFileItem &i : l) {
            m_todos.removeIf([&](const KFileItem &x) { return x.url() == i.url(); });
            m_selecao.remove(i.url());
        }
        m_adiar.start(); atualizarEspaco();
    });
    connect(&m_lister, &KCoreDirLister::refreshItems, this, [this](const QList<QPair<KFileItem, KFileItem>> &l) {
        for (const auto &par : l) {
            for (KFileItem &x : m_todos) if (x.url() == par.first.url()) { x = par.second; break; }
            if (m_selecao.remove(par.first.url())) m_selecao.insert(par.second.url());
        }
        m_adiar.start();
    });
    connect(&m_vigia, &KDirWatch::deleted, this, [this](const QString &p) {
        if (!m_url.isLocalFile() || QDir::cleanPath(p) != QDir::cleanPath(m_url.toLocalFile())) return;
        m_todos.clear(); m_selecao.clear(); remontar(); Q_EMIT selecaoMudou();        // (vazia primeiro: o aviso sai só no meio da janela)
        m_erro = QStringLiteral("Esta pasta não existe mais"); Q_EMIT erroMudou();
    });
    connect(&m_vigia, &KDirWatch::created, this, [this](const QString &p) {
        if (m_erro.isEmpty() || !m_url.isLocalFile() || QDir::cleanPath(p) != QDir::cleanPath(m_url.toLocalFile())) return;
        m_erro.clear(); Q_EMIT erroMudou(); m_lister.openUrl(m_url, KCoreDirLister::Reload);
    });
    connect(&m_lister, &KCoreDirLister::redirection, this, [this](const QUrl &, const QUrl &novo) {
        m_url = novo; Q_EMIT urlMudou();
    });
    connect(&m_lister, &KCoreDirLister::jobError, this, [this](KIO::Job *j) {
        // em português de gente: o texto do KIO fala de "KIO worker" e "protocolo"
        const int c = j ? j->error() : 0;
        m_erro = !c ? QString()
            : c == KIO::ERR_CANNOT_CREATE_WORKER || c == KIO::ERR_UNSUPPORTED_PROTOCOL || c == KIO::ERR_UNSUPPORTED_ACTION || c == KIO::ERR_MALFORMED_URL ? QStringLiteral("Este lugar não abre neste computador")
            : c == KIO::ERR_DOES_NOT_EXIST ? QStringLiteral("Esta pasta não existe mais")
            : c == KIO::ERR_ACCESS_DENIED || c == KIO::ERR_CANNOT_ENTER_DIRECTORY || c == KIO::ERR_CANNOT_OPEN_FOR_READING ? QStringLiteral("Você não tem permissão para ver esta pasta")
            : c == KIO::ERR_CANNOT_CONNECT || c == KIO::ERR_UNKNOWN_HOST || c == KIO::ERR_CONNECTION_BROKEN || c == KIO::ERR_SERVER_TIMEOUT ? QStringLiteral("Sem resposta. Veja a internet e se o outro computador está ligado")
            : c == KIO::ERR_CANNOT_AUTHENTICATE || c == KIO::ERR_CANNOT_LOGIN ? QStringLiteral("O usuário ou a senha não foram aceitos")
            : QStringLiteral("Não consegui abrir esta pasta");
        Q_EMIT erroMudou();
    });
}

int Pasta::rowCount(const QModelIndex &pai) const { return pai.isValid() ? 0 : int(m_itens.size()); }

QHash<int, QByteArray> Pasta::roleNames() const
{
    return {{Nome, "nome"}, {Url, "url"}, {Caminho, "caminho"}, {Icone, "icone"}, {EhPasta, "ehPasta"},
            {EhImagem, "ehImagem"}, {EhVideo, "ehVideo"}, {Tipo, "tipo"}, {Tamanho, "tamanho"}, {Modificado, "modificado"},
            {Selecionado, "selecionado"}, {Oculto, "oculto"}, {Etiquetas, "etiquetas"}, {Link, "link"}};
}

QVariant Pasta::data(const QModelIndex &indice, int papel) const
{
    if (!indice.isValid() || indice.row() >= m_itens.size()) return {};
    const KFileItem &i = m_itens.at(indice.row());
    switch (papel) {
    case Qt::DisplayRole:
    case Nome: return i.text();
    case Url: return i.url();
    case Caminho: return i.localPath();
    case Icone: {
        // programa do Windows: o ícone dele mesmo (lido do .exe pelo image://icone/exe:<caminho>)
        static const QStringList exe{QStringLiteral("application/x-ms-dos-executable"), QStringLiteral("application/x-msdownload"),
                                     QStringLiteral("application/vnd.microsoft.portable-executable"), QStringLiteral("application/x-ms-ne-executable")};
        if (!i.localPath().isEmpty() && exe.contains(i.mimetype()))
            return QStringLiteral("exe:") + QString::fromLatin1(QUrl::toPercentEncoding(i.localPath()));
        return i.iconName();
    }
    case EhPasta: return i.isDir();
    case EhImagem: {
        const QString m = i.mimetype();
        return m.startsWith(QLatin1String("image/")) && !m.contains(QLatin1String("svg")) && !i.localPath().isEmpty();
    }
    case EhVideo: return i.mimetype().startsWith(QLatin1String("video/")) && !i.localPath().isEmpty();
    case Tipo: return i.isDir() ? QStringLiteral("Pasta") : Tipos::nome(i.mimetype(), i.mimeComment(), QFileInfo(i.name()).suffix());
    case Tamanho: return i.isDir() ? QStringLiteral("—") : Tamanho::disco(double(i.size()));
    case Modificado: {
        const QDateTime d = i.time(KFileItem::ModificationTime).toLocalTime();
        return d.isValid() ? BR.toString(d, QStringLiteral("d 'de' MMM 'de' yyyy, ") + Hora::formato()) : QString();
    }
    case Selecionado: return m_selecao.contains(i.url());
    case Oculto: return i.isHidden();
    case Etiquetas: return Etiquetas::coresDe(i.localPath());
    case Link: return i.isLink();
    }
    return {};
}

void Pasta::setUrl(const QUrl &url)
{
    if (!url.isValid()) return;
    QUrl u = url.adjusted(QUrl::StripTrailingSlash);
    if (u.path().isEmpty() && !u.isLocalFile()) u.setPath(QStringLiteral("/"));
    if (u.isLocalFile() && u.toLocalFile().isEmpty()) u = QUrl::fromLocalFile(QStringLiteral("/"));
    if (u == m_url) return;
    m_url = u;
    m_selecao.clear();
    m_ancora.clear();
    m_atual = -1;
    m_erro.clear();
    m_filtro.clear();
    Q_EMIT erroMudou(); Q_EMIT filtroMudou(); Q_EMIT selecaoMudou(); Q_EMIT atualMudou();
    Q_EMIT urlMudou();
    beginResetModel();
    m_todos.clear();
    m_itens.clear();
    endResetModel();
    Q_EMIT contagemMudou();
    if (!m_vigiada.isEmpty()) m_vigia.removeDir(m_vigiada);
    m_vigiada = m_url.isLocalFile() ? m_url.toLocalFile() : QString();
    if (!m_vigiada.isEmpty()) m_vigia.addDir(m_vigiada);
    if (m_url.scheme() == QLatin1String("computador")) {          // a página dos discos: não há o que listar
        m_lister.stop(); if (m_carregando) { m_carregando = false; Q_EMIT carregandoMudou(); }
        atualizarEspaco(); QTimer::singleShot(0, this, &Pasta::listado); return;
    }
    m_lister.openUrl(m_url);
}

QString Pasta::titulo() const { return nomeDoLugar(m_url); }

QVariantList Pasta::migalhas() const
{
    QVariantList r;
    auto pedaco = [&](const QString &nome, const QUrl &u) { r.append(QVariantMap{{QStringLiteral("nome"), nome}, {QStringLiteral("url"), u}}); };
    if (const QVariantMap n = Nuvens::de(m_url); !n.isEmpty()) {
        QUrl u = n.value(QStringLiteral("url")).toUrl(); pedaco(n.value(QStringLiteral("nome")).toString(), u);
        for (const QString &s : QDir::cleanPath(m_url.path()).mid(u.path().size() - 1).split(QLatin1Char('/'), Qt::SkipEmptyParts)) { u.setPath((u.path().endsWith(QLatin1Char('/')) ? u.path() : u.path() + QLatin1Char('/')) + s); pedaco(s, u); }
        return r;
    }
    if (!m_url.isLocalFile()) { pedaco(titulo(), m_url); return r; }
    const QString p = QDir::cleanPath(m_url.toLocalFile());
    pedaco(QStringLiteral("Este computador"), QUrl(QStringLiteral("computador:/")));
    QString base = QStringLiteral("/");
    QString resto = p.mid(1);
    static const QRegularExpression volume(QStringLiteral("^(/run)?/media/[^/]+/[^/]+"));        // um pendrive ou HD: começa no nome dele
    if (p == casa() || p.startsWith(casa() + QLatin1Char('/'))) {
        pedaco(QStringLiteral("Pasta pessoal"), QUrl::fromLocalFile(casa()));
        base = casa();
        resto = p.mid(casa().size() + 1);
    } else if (const auto v = volume.match(p); v.hasMatch()) {
        base = v.captured(0); resto = p.mid(base.size() + 1);
        pedaco(base.section(QLatin1Char('/'), -1), QUrl::fromLocalFile(base));
    } else pedaco(QStringLiteral("Arquivos do sistema"), QUrl::fromLocalFile(QStringLiteral("/")));
    for (const QString &s : resto.split(QLatin1Char('/'), Qt::SkipEmptyParts)) {
        base = base.endsWith(QLatin1Char('/')) ? base + s : base + QLatin1Char('/') + s;
        pedaco(s, QUrl::fromLocalFile(base));
    }
    return r;
}

void Pasta::setFiltro(const QString &f)
{
    if (f == m_filtro) return;
    m_filtro = f;
    Q_EMIT filtroMudou();
    remontar();
}

void Pasta::setOcultos(bool o)
{
    if (o == m_ocultos) return;
    m_ocultos = o;
    Q_EMIT ocultosMudou();
    remontar();
}

void Pasta::setOrdem(int o)
{
    if (o == m_ordem || o < 0 || o > 3) return;
    m_ordem = o;
    Q_EMIT ordemMudou();
    remontar();
}

void Pasta::setAtual(int i)
{
    i = std::clamp(i, -1, int(m_itens.size()) - 1);
    if (i == m_atual) return;
    m_atual = i;
    Q_EMIT atualMudou();
}

void Pasta::setAceita(const QStringList &a)
{
    if (a == m_aceita) return;
    m_aceita = a; m_mimes.clear(); m_globs.clear();
    if (!a.contains(QLatin1String("*")) && !a.contains(QLatin1String("*.*")))
        for (const QString &p : a) {
            if (p.contains(QLatin1Char('/'))) m_mimes << p;
            else m_globs << QRegularExpression(QRegularExpression::wildcardToRegularExpression(p), QRegularExpression::CaseInsensitiveOption);
        }
    Q_EMIT aceitaMudou();
    remontar();
}

bool Pasta::passa(const KFileItem &i) const
{
    if (!i.isDir()) {
        if (m_soPastas) return false;
        if (!m_mimes.isEmpty() || !m_globs.isEmpty()) {
            bool ok = false;
            for (const QRegularExpression &g : m_globs) if (g.match(i.name()).hasMatch()) { ok = true; break; }
            if (!ok && !m_mimes.isEmpty()) {
                const QMimeType t = i.currentMimeType();
                for (const QString &m : m_mimes) if (m.endsWith(QLatin1String("/*")) ? t.name().startsWith(QStringView(m).chopped(1)) : t.inherits(m)) { ok = true; break; }
            }
            if (!ok) return false;
        }
    }
    if (!m_ocultos && i.isHidden()) return false;
    if (!m_filtro.isEmpty() && !i.text().contains(m_filtro, Qt::CaseInsensitive)) return false;
    return true;
}

bool Pasta::antes(const KFileItem &a, const KFileItem &b) const
{
    if (a.isDir() != b.isDir()) return a.isDir();      // pastas primeiro
    switch (m_ordem) {
    case 1: {   // data: mais novo primeiro
        const QDateTime da = a.time(KFileItem::ModificationTime), db = b.time(KFileItem::ModificationTime);
        if (da != db) return da > db;
        break;
    }
    case 2:     // tamanho: maior primeiro
        if (a.size() != b.size()) return a.size() > b.size();
        break;
    case 3: {   // tipo
        const int c = m_collator.compare(a.mimeComment(), b.mimeComment());
        if (c) return c < 0;
        break;
    }
    default: break;
    }
    return m_collator.compare(a.text(), b.text()) < 0;
}

void Pasta::remontar()
{
    m_adiar.stop();
    const QUrl focada = (m_atual >= 0 && m_atual < m_itens.size()) ? m_itens.at(m_atual).url() : QUrl();
    QList<KFileItem> novos;
    novos.reserve(m_todos.size());
    for (const KFileItem &i : std::as_const(m_todos)) if (passa(i)) novos.append(i);
    std::stable_sort(novos.begin(), novos.end(), [this](const KFileItem &a, const KFileItem &b) { return antes(a, b); });

    // a seleção só guarda o que ainda aparece
    QSet<QUrl> visiveis;
    for (const KFileItem &i : std::as_const(novos)) visiveis.insert(i.url());
    const int antesSel = m_selecao.size();
    m_selecao.intersect(visiveis);

    // mudança pequena (entrou ou saiu algum item) vira inserção/remoção de linhas: os itens que ficam não são
    // refeitos (o campo de renomear, a miniatura e o motion continuam onde estão); o resto é refeito inteiro
    const int antes = int(m_itens.size());
    bool feito = false;
    if (!m_itens.isEmpty() && !novos.isEmpty()) {
        QSet<QUrl> novosUrls;
        for (const KFileItem &i : std::as_const(novos)) novosUrls.insert(i.url());
        // 1) tira o que saiu (de trás para a frente)
        for (int k = int(m_itens.size()) - 1; k >= 0; --k) {
            if (novosUrls.contains(m_itens.at(k).url())) continue;
            beginRemoveRows(QModelIndex(), k, k);
            m_itens.removeAt(k);
            endRemoveRows();
        }
        // 2) os que ficaram precisam estar na mesma ordem da lista nova
        QList<QUrl> ficaram;
        for (const KFileItem &i : std::as_const(m_itens)) ficaram.append(i.url());
        QList<QUrl> ordemNova;
        QSet<QUrl> ficaramSet(ficaram.cbegin(), ficaram.cend());
        for (const KFileItem &i : std::as_const(novos)) if (ficaramSet.contains(i.url())) ordemNova.append(i.url());
        if (ficaram == ordemNova) {
            // 3) põe os novos nos lugares certos
            for (int k = 0; k < novos.size(); ++k) {
                if (k < m_itens.size() && m_itens.at(k).url() == novos.at(k).url()) { m_itens[k] = novos.at(k); continue; }
                beginInsertRows(QModelIndex(), k, k);
                m_itens.insert(k, novos.at(k));
                endInsertRows();
            }
            if (!m_itens.isEmpty()) Q_EMIT dataChanged(index(0), index(int(m_itens.size()) - 1));
            feito = true;
        }
    }
    if (!feito) {
        beginResetModel();
        m_itens = novos;
        endResetModel();
    }
    if (int(m_itens.size()) != antes || !feito) Q_EMIT contagemMudou();
    if (m_selecao.size() != antesSel) Q_EMIT selecaoMudou();
    m_atual = focada.isValid() ? indiceDe(focada) : -1;
    Q_EMIT atualMudou();
}

void Pasta::atualizarEspaco()
{
    QString t;
    if (m_url.isLocalFile()) {
        const QStorageInfo s(m_url.toLocalFile());
        if (s.isValid() && s.bytesAvailable() >= 0) {
            const qint64 b = s.bytesAvailable();
            t = Tamanho::disco(double(b)) + QStringLiteral(" livres");
        }
    }
    if (t != m_espaco) { m_espaco = t; Q_EMIT espacoMudou(); }
}

void Pasta::selecionar(int i, int modo)
{
    if (i < 0 || i >= m_itens.size()) { if (modo == 0) limparSelecao(); return; }
    const QUrl u = m_itens.at(i).url();
    if (modo == 2 && m_ancora.isValid()) {
        const int a = indiceDe(m_ancora);
        if (a >= 0) {
            m_selecao.clear();
            for (int k = std::min(a, i); k <= std::max(a, i); ++k) m_selecao.insert(m_itens.at(k).url());
        } else {
            m_selecao = {u};
            m_ancora = u;
        }
    } else if (modo == 1) {
        if (!m_selecao.remove(u)) m_selecao.insert(u);
        m_ancora = u;
    } else if (modo == 3) {
        m_selecao.insert(u);
    } else {
        m_selecao = {u};
        m_ancora = u;
    }
    setAtual(i);
    Q_EMIT dataChanged(index(0), index(int(m_itens.size()) - 1), {Selecionado});
    Q_EMIT selecaoMudou();
}

void Pasta::selecionarTudo()
{
    for (const KFileItem &i : std::as_const(m_itens)) m_selecao.insert(i.url());
    if (!m_itens.isEmpty()) Q_EMIT dataChanged(index(0), index(int(m_itens.size()) - 1), {Selecionado});
    Q_EMIT selecaoMudou();
}

void Pasta::limparSelecao()
{
    if (m_selecao.isEmpty()) return;
    m_selecao.clear();
    if (!m_itens.isEmpty()) Q_EMIT dataChanged(index(0), index(int(m_itens.size()) - 1), {Selecionado});
    Q_EMIT selecaoMudou();
}

void Pasta::selecionarIndices(const QList<int> &indices, bool somar)
{
    QSet<QUrl> s = somar ? m_selecao : QSet<QUrl>();
    for (int i : indices) if (i >= 0 && i < m_itens.size()) s.insert(m_itens.at(i).url());
    if (s == m_selecao) return;
    m_selecao = s;
    if (!indices.isEmpty()) m_ancora = m_itens.value(indices.first()).url();
    if (!m_itens.isEmpty()) Q_EMIT dataChanged(index(0), index(int(m_itens.size()) - 1), {Selecionado});
    Q_EMIT selecaoMudou();
}

void Pasta::selecionarUrls(const QList<QUrl> &urls)
{
    m_selecao.clear();
    int primeiro = -1;
    for (const QUrl &u : urls) {
        const int i = indiceDe(u);
        if (i >= 0) { m_selecao.insert(m_itens.at(i).url()); if (primeiro < 0) primeiro = i; }
    }
    if (primeiro >= 0) { setAtual(primeiro); m_ancora = m_itens.at(primeiro).url(); }
    if (!m_itens.isEmpty()) Q_EMIT dataChanged(index(0), index(int(m_itens.size()) - 1), {Selecionado});
    Q_EMIT selecaoMudou();
}

QList<QUrl> Pasta::urlsSelecionadas() const
{
    QList<QUrl> r;
    for (const KFileItem &i : m_itens) if (m_selecao.contains(i.url())) r.append(i.url());   // na ordem da tela
    return r;
}

QStringList Pasta::textoSelecionadas() const
{
    QStringList r;
    for (const QUrl &u : urlsSelecionadas()) r.append(u.toString(QUrl::FullyEncoded));
    return r;
}

QVariantMap Pasta::item(int i) const
{
    if (i < 0 || i >= m_itens.size()) return {};
    QVariantMap m;
    const auto nomes = roleNames();
    for (auto it = nomes.cbegin(); it != nomes.cend(); ++it) m.insert(QString::fromLatin1(it.value()), data(index(i), it.key()));
    m.insert(QStringLiteral("mime"), m_itens.at(i).mimetype());
    m.insert(QStringLiteral("escrevivel"), m_itens.at(i).isWritable());
    return m;
}

int Pasta::indiceDe(const QUrl &url) const
{
    const QUrl alvo = url.adjusted(QUrl::StripTrailingSlash);
    for (int k = 0; k < m_itens.size(); ++k) if (m_itens.at(k).url().adjusted(QUrl::StripTrailingSlash) == alvo) return k;
    return -1;
}

int Pasta::indicePorInicio(const QString &texto, int depoisDe) const
{
    const int n = int(m_itens.size());
    for (int d = 1; d <= n; ++d) {
        const int k = (depoisDe + d + n) % n;
        if (m_itens.at(k).text().startsWith(texto, Qt::CaseInsensitive)) return k;
    }
    return -1;
}

bool Pasta::selecionado(int i) const { return i >= 0 && i < m_itens.size() && m_selecao.contains(m_itens.at(i).url()); }

void Pasta::recarregar()
{
    m_lister.openUrl(m_url, KCoreDirLister::Reload);
}

void Pasta::mostrarEtiqueta(const QString &etiqueta)
{
    m_lister.stop();
    QUrl u;
    u.setScheme(QStringLiteral("etiqueta"));
    u.setPath(QLatin1Char('/') + etiqueta);
    m_url = u;
    m_selecao.clear(); m_ancora.clear(); m_atual = -1; m_erro.clear(); m_filtro.clear();
    Q_EMIT erroMudou(); Q_EMIT filtroMudou(); Q_EMIT selecaoMudou(); Q_EMIT atualMudou(); Q_EMIT urlMudou();
    beginResetModel(); m_todos.clear(); m_itens.clear(); endResetModel();
    Q_EMIT contagemMudou();
    m_carregando = true; Q_EMIT carregandoMudou();
    disconnect(&m_busca, nullptr, this, nullptr);
    connect(&m_busca, &QFutureWatcher<QList<QUrl>>::finished, this, [this, u] {
        if (m_url != u) return;
        for (const QUrl &a : m_busca.result()) m_todos.append(KFileItem(a));
        m_carregando = false; Q_EMIT carregandoMudou();
        remontar(); Q_EMIT listado();
    });
    m_busca.setFuture(QtConcurrent::run([etiqueta] { return Etiquetas::procurar(etiqueta); }));
}
