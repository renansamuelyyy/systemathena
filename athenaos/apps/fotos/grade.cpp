#include "grade.h"
#include <QLocale>
#include <algorithm>
#include <cmath>
#include "imagens.h"

static const QLocale PT(QLocale::Portuguese, QLocale::Brazil);
static QString cap(QString s) { if (!s.isEmpty()) s[0] = s[0].toUpper(); return s; }
static const double VAO = 6, TITULO = 44, ENTRE = 20;

Grade::Grade(Biblioteca *b, QObject *pai) : QAbstractListModel(pai), m_b(b)
{
    connect(b, &Biblioteca::mudou, this, [this] { refazer(true); });
    connect(b, &Biblioteca::fotoMudou, this, &Grade::pintar);
}

QHash<int, QByteArray> Grade::roleNames() const
{
    return {{TipoP, "tipo"}, {XP, "px"}, {YP, "py"}, {WP, "pw"}, {HP, "ph"}, {IdP, "fid"}, {TituloP, "titulo"}, {SubP, "sub"}, {MiniP, "mini"}, {VideoP, "video"},
            {DuracaoP, "duracao"}, {FavoritaP, "favorita"}, {EscolhidaP, "escolhida"}, {NomeP, "nome"}};
}

QVariant Grade::data(const QModelIndex &i, int papel) const
{
    const int k = m_de + i.row();
    if (k < 0 || k >= int(m_pecas.size())) return {};
    const Peca &p = m_pecas[k];
    switch (papel) {
    case TipoP: return int(p.tipo);
    case XP: return double(p.x);
    case YP: return p.y;
    case WP: return double(p.w);
    case HP: return double(p.h);
    case IdP: return p.id;
    case TituloP: return p.rot >= 0 ? m_rotulos[p.rot].first : QString();
    case SubP: return p.rot >= 0 ? m_rotulos[p.rot].second : QString();
    }
    if (p.tipo) return {};
    const Foto &f = m_b->foto(p.id);
    switch (papel) {
    case MiniP: return enderecoMini(f);
    case VideoP: return f.video;
    case DuracaoP: return f.duracao;
    case FavoritaP: return m_b->favorita(p.id);
    case EscolhidaP: return m_sel.contains(p.id);
    case NomeP: return f.caminho.section(QLatin1Char('/'), -1);
    }
    return {};
}

void Grade::setVista(const QString &v) { if (v == m_vista) return; m_vista = v; largar(); refazer(true); Q_EMIT vistaMudou(); }
void Grade::setBusca(const QString &v) { if (v == m_busca) return; m_busca = v; largar(); refazer(true); Q_EMIT buscaMudou(); }
void Grade::setModo(const QString &v) { if (v == m_modo) return; m_modo = v; refazer(false); Q_EMIT modoMudou(); }
void Grade::setLargura(qreal v) { v = std::floor(v); if (v == m_largura || v < 100) return; m_largura = v; refazer(false); Q_EMIT larguraMudou(); }

QPair<QString, QString> Grade::rotulo(const QDate &d)
{
    const QDate h = QDate::currentDate();
    const QString semana = PT.standaloneDayName(d.dayOfWeek()).toLower();
    const QString dia = PT.toString(d, d.year() == h.year() ? QStringLiteral("d 'de' MMMM") : QStringLiteral("d 'de' MMMM 'de' yyyy"));
    const int n = int(d.daysTo(h));
    if (n == 0) return {QStringLiteral("Hoje"), semana + QStringLiteral(", ") + dia};
    if (n == 1) return {QStringLiteral("Ontem"), semana + QStringLiteral(", ") + dia};
    if (n > 1 && n < 7) return {cap(semana), dia};
    return {dia, semana};
}
void Grade::setZoom(qreal v)
{
    v = std::clamp(v, .3, 3.2);
    if (qFuzzyCompare(v, m_zoom)) return;
    m_zoom = v; Q_EMIT zoomMudou();
    refazer(false);
}

void Grade::refazer(bool lista)
{
    beginResetModel();
    if (lista) {
        m_ids = m_b->ids(m_vista, m_busca);
        m_onde.clear();
        m_onde.reserve(int(m_ids.size()));
        for (int k = 0; k < int(m_ids.size()); ++k) m_onde.insert(m_ids[k], k);
        const int antes = m_ordem.size();
        m_ordem.removeIf([this](int i) { return !m_onde.contains(i); });
        m_sel = QSet<int>(m_ordem.cbegin(), m_ordem.cend());
        if (antes != m_ordem.size()) QMetaObject::invokeMethod(this, &Grade::escolhidasMudou, Qt::QueuedConnection);
    }
    montar();
    m_de = m_ate = 0;
    endResetModel();
    verEntre(m_vde, m_vate);
    Q_EMIT refeita();
}

void Grade::montar()
{
    m_pecas.clear(); m_peca.clear(); m_rotulos.clear(); m_dias.clear(); m_marcas.clear();
    m_altura = 0; m_maior = 60;
    const double W = m_largura;
    if (W < 100 || m_ids.empty()) return;
    m_pecas.reserve(m_ids.size() + 64);
    const auto diaDe = [this](int id) { return QDateTime::fromMSecsSinceEpoch(m_b->foto(id).data).date(); };
    const bool semDias = m_vista == QLatin1String("apagadas") || m_vista == QLatin1String("pasta");
    double y = 0;
    const auto foto = [&](int id, double x, double yy, double w, double h) {
        m_peca.insert(id, int(m_pecas.size()));
        m_pecas.push_back({0, float(x), float(w), float(h), yy, id, -1});
        m_maior = std::max(m_maior, h);
    };
    if (m_modo == QLatin1String("tudo")) {
        // quadradinhos, sem títulos
        const int n = std::max(2, int(std::floor((W + 3) / (108 * m_zoom + 3))));
        const double l = (W - 3.0 * (n - 1)) / n;
        QDate ult;
        for (int k = 0; k < int(m_ids.size()); ++k) {
            const double x = (k % n) * (l + 3), yy = (k / n) * (l + 3);
            foto(m_ids[k], x, yy, l, l);
            const QDate d = diaDe(m_ids[k]);
            if (d != ult) { ult = d; m_dias.push_back({d, yy}); }
        }
        y = std::ceil(double(m_ids.size()) / n) * (l + 3);
    } else {
        const double alvo = std::min(W * .72, std::clamp(W * .178, 132.0, 250.0) * m_zoom);
        const int maximo = std::max(14, int(14 / m_zoom) + 2);          // fotos por linha
        const auto prop = [this](int id) { return std::clamp(m_b->foto(id).proporcao(), .56, 2.9); };
        // linhas justificadas: escolhe as quebras que deixam as alturas mais perto do ideal
        const auto linhas = [&](const std::vector<int> &g) {
            const int n = int(g.size());
            std::vector<double> soma(n + 1, 0), custo(n + 1, 1e18);
            std::vector<int> de(n + 1, 0);
            for (int i = 0; i < n; ++i) soma[i + 1] = soma[i] + prop(g[i]);
            custo[0] = 0;
            for (int j = 1; j <= n; ++j)
                for (int i = j - 1; i >= 0 && i >= j - maximo; --i) {
                    const double s = soma[j] - soma[i], h = (W - VAO * (j - i - 1)) / s;
                    double c;
                    if (j == n && h > alvo * 1.25) c = std::pow((h - alvo) / alvo, 2) * .12 + .05;      // última linha solta, sem esticar
                    else c = std::pow((h - alvo) / alvo, 2) * (h < alvo * .62 ? 6 : 1) + (h > alvo * 1.9 ? 3 : 0);
                    if (custo[i] + c < custo[j]) { custo[j] = custo[i] + c; de[j] = i; }
                }
            std::vector<int> q;
            for (int j = n; j > 0; j = de[j]) q.push_back(j);
            std::reverse(q.begin(), q.end());
            int i = 0;
            for (int j : q) {
                const double s = soma[j] - soma[i];
                double h = (W - VAO * (j - i - 1)) / s;
                const bool solta = j == n && h > alvo * 1.25;
                if (solta) h = std::min(alvo * 1.12, h);
                h = std::min(h, alvo * 2.1);
                double x = 0;
                for (int k = i; k < j; ++k) {
                    double w = prop(g[k]) * h;
                    if (k == j - 1 && !solta && W - x - w < 3) w = W - x;
                    foto(g[k], x, y, w, h);
                    x += w + VAO;
                }
                y += h + VAO;
                i = j;
            }
        };
        if (semDias) linhas(m_ids);
        else {
            struct D { QDate d; std::vector<int> g; double natural; };
            std::vector<D> ds;
            for (int id : m_ids) { const QDate d = diaDe(id); if (ds.empty() || ds.back().d != d) ds.push_back({d, {}, 0}); ds.back().g.push_back(id); }
            for (D &d : ds) { for (int i : d.g) d.natural += prop(i) * alvo; d.natural += VAO * (d.g.size() - 1); }
            const auto titulo = [&](const QDate &d, double x, double w) {
                m_rotulos.push_back(rotulo(d));
                m_pecas.push_back({1, float(x), float(w), float(TITULO), y, -1, int(m_rotulos.size()) - 1});
                m_dias.push_back({d, y});
            };
            for (size_t k = 0; k < ds.size();) {
                // dias com poucas fotos dividem a mesma linha
                size_t f = k; double x = 0;
                while (f < ds.size() && ds[f].natural < W * .72) {
                    const double w = std::max(ds[f].natural, 300.0);
                    if (f > k && x + w > W) break;
                    x += w + ENTRE; ++f;
                }
                if (f == k) { titulo(ds[k].d, 0, W); y += TITULO; linhas(ds[k].g); ++k; }
                else {
                    x = 0;
                    std::vector<double> xs;
                    for (size_t c = k; c < f; ++c) { const double w = std::max(ds[c].natural, 300.0); titulo(ds[c].d, x, f == k + 1 ? W : w); xs.push_back(x); x += w + ENTRE; }
                    y += TITULO;
                    for (size_t c = k; c < f; ++c) { double px = xs[c - k]; for (int i : ds[c].g) { const double w = prop(i) * alvo; foto(i, px, y, w, alvo); px += w + VAO; } }
                    y += alvo + VAO;
                    k = f;
                }
                y += ENTRE - VAO;
            }
        }
    }
    m_altura = y;
    // o trilho do tempo: anos e meses
    if (!semDias) {
        int ano = 0, mes = 0;
        for (const auto &d : m_dias) {
            if (d.first.year() != ano) { ano = d.first.year(); mes = 0; m_marcas << QVariantMap{{QStringLiteral("texto"), QString::number(ano)}, {QStringLiteral("y"), d.second}, {QStringLiteral("ano"), true}, {QStringLiteral("chave"), QString::number(ano)}}; }
            if (d.first.month() != mes) { mes = d.first.month(); m_marcas << QVariantMap{{QStringLiteral("texto"), PT.toString(d.first, QStringLiteral("MMM")).remove(QLatin1Char('.')).toLower()}, {QStringLiteral("y"), d.second}, {QStringLiteral("ano"), false}, {QStringLiteral("chave"), d.first.toString(QStringLiteral("yyyy-MM"))}}; }
        }
    }
}

void Grade::verEntre(qreal de, qreal ate)
{
    m_vde = de; m_vate = ate;
    int a = 0, b = 0;
    if (!m_pecas.empty() && ate > de) {
        const auto antes = [](const Peca &p, double y) { return p.y < y; };
        a = int(std::lower_bound(m_pecas.begin(), m_pecas.end(), de - m_maior, antes) - m_pecas.begin());
        b = int(std::lower_bound(m_pecas.begin(), m_pecas.end(), ate, antes) - m_pecas.begin());
    }
    if (a == m_de && b == m_ate) return;
    if (a >= m_ate || b <= m_de) {       // pulou para longe: troca tudo
        beginResetModel(); m_de = a; m_ate = b; endResetModel();
        return;
    }
    if (a > m_de) { beginRemoveRows({}, 0, a - m_de - 1); m_de = a; endRemoveRows(); }
    if (b < m_ate) { beginRemoveRows({}, b - m_de, m_ate - m_de - 1); m_ate = b; endRemoveRows(); }
    if (a < m_de) { beginInsertRows({}, 0, m_de - a - 1); m_de = a; endInsertRows(); }
    if (b > m_ate) { beginInsertRows({}, m_ate - m_de, b - m_de - 1); m_ate = b; endInsertRows(); }
}

void Grade::pintar(int id)
{
    const int k = m_peca.value(id, -1);
    if (k >= m_de && k < m_ate) { const auto i = index(k - m_de); Q_EMIT dataChanged(i, i, {FavoritaP, EscolhidaP, MiniP, NomeP}); }
}

int Grade::indiceDe(int id) const { return m_onde.value(id, -1); }
QRectF Grade::lugarDe(int id) const { const int k = m_peca.value(id, -1); if (k < 0) return {}; const Peca &p = m_pecas[k]; return {p.x, p.y, p.w, p.h}; }

qreal Grade::alturaDe(const QString &chave) const
{
    for (const auto &d : m_dias) if (d.first.toString(QStringLiteral("yyyy-MM")).startsWith(chave)) return d.second;
    return 0;
}
QString Grade::dataEm(qreal y) const
{
    if (m_dias.empty()) return {};
    auto i = std::upper_bound(m_dias.begin(), m_dias.end(), y + 1, [](double v, const auto &d) { return v < d.second; });
    if (i != m_dias.begin()) --i;
    return i->first.toString(QStringLiteral("yyyy-MM"));
}
int Grade::topoEm(qreal y) const
{
    for (int k = int(std::lower_bound(m_pecas.begin(), m_pecas.end(), y - m_maior, [](const Peca &p, double v) { return p.y < v; }) - m_pecas.begin()); k < int(m_pecas.size()); ++k)
        if (!m_pecas[k].tipo && m_pecas[k].y + m_pecas[k].h > y) return m_pecas[k].id;
    return -1;
}

void Grade::escolher(int id, bool sim)
{
    if (!m_onde.contains(id) || m_sel.contains(id) == sim) { if (sim) m_ultima = id; return; }
    if (sim) { m_sel.insert(id); m_ordem << id; m_ultima = id; } else { m_sel.remove(id); m_ordem.removeAll(id); }
    pintar(id);
    Q_EMIT escolhidasMudou();
}
void Grade::escolherAte(int id)
{
    int a = m_onde.value(m_ultima, -1);
    const int b = m_onde.value(id, -1);
    if (b < 0) return;
    if (a < 0) a = b;
    for (int k = std::min(a, b); k <= std::max(a, b); ++k) if (!m_sel.contains(m_ids[k])) { m_sel.insert(m_ids[k]); m_ordem << m_ids[k]; pintar(m_ids[k]); }
    m_ultima = id;
    Q_EMIT escolhidasMudou();
}
void Grade::escolherTodas()
{
    m_ordem = QList<int>(m_ids.begin(), m_ids.end());
    m_sel = QSet<int>(m_ids.begin(), m_ids.end());
    if (m_ate > m_de) Q_EMIT dataChanged(index(0), index(m_ate - m_de - 1), {EscolhidaP});
    Q_EMIT escolhidasMudou();
}
void Grade::escolherDentro(qreal x, qreal y, qreal w, qreal h, const QList<int> &base)
{
    const QRectF r(x, y, w, h);
    QList<int> l = base;
    QSet<int> s(base.cbegin(), base.cend());
    for (int k = int(std::lower_bound(m_pecas.begin(), m_pecas.end(), y - m_maior, [](const Peca &p, double v) { return p.y < v; }) - m_pecas.begin()); k < int(m_pecas.size()) && m_pecas[k].y < y + h; ++k) {
        const Peca &p = m_pecas[k];
        if (!p.tipo && !s.contains(p.id) && r.intersects(QRectF(p.x, p.y, p.w, p.h))) { l << p.id; s.insert(p.id); }
    }
    if (s == m_sel) return;
    m_ordem = l; m_sel = s;
    if (m_ate > m_de) Q_EMIT dataChanged(index(0), index(m_ate - m_de - 1), {EscolhidaP});
    Q_EMIT escolhidasMudou();
}
void Grade::largar()
{
    if (m_sel.isEmpty()) return;
    m_sel.clear(); m_ordem.clear(); m_ultima = -1;
    if (m_ate > m_de) Q_EMIT dataChanged(index(0), index(m_ate - m_de - 1), {EscolhidaP});
    Q_EMIT escolhidasMudou();
}

int Grade::vizinha(int id, int dx, int dy) const
{
    const int k = m_onde.value(id, -1);
    if (k < 0) return m_ids.empty() ? -1 : m_ids.front();
    if (dx) return idEm(std::clamp(k + dx, 0, int(m_ids.size()) - 1));
    // para cima e para baixo: a foto da linha vizinha mais perto do meio desta
    const Peca &p = m_pecas[m_peca.value(id)];
    const double cx = p.x + p.w / 2;
    int melhor = id; double linha = -1, d = 1e18;
    for (int q = m_peca.value(id) + dy; q >= 0 && q < int(m_pecas.size()); q += dy) {
        const Peca &o = m_pecas[q];
        if (o.tipo || std::abs(o.y - p.y) < 1) continue;
        if (linha < 0) linha = o.y;
        else if (std::abs(o.y - linha) > 1) break;
        const double e = std::abs(o.x + o.w / 2 - cx);
        if (e < d) { d = e; melhor = o.id; }
    }
    return melhor;
}
