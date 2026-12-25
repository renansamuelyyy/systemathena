#pragma once
// Documento: um PDF aberto. Páginas, texto, procura, marcas (realce, texto, assinatura), formulários e o salvar no próprio PDF.
// Quem desenha as páginas é outra linha de execução; as duas dividem o mesmo PDF, uma de cada vez (Trava).
#include <QAbstractListModel>
#include <QColor>
#include <QHash>
#include <QMutex>
#include <QObject>
#include <QPointF>
#include <QRectF>
#include <QTimer>
#include <QVariantMap>
#include <atomic>
#include <memory>
#include <poppler-qt6.h>

struct Miolo { std::unique_ptr<Poppler::Document> pdf; QMutex tranca; std::atomic<int> querem{0}; QList<QSizeF> tamanhos; };
struct Trava { explicit Trava(Miolo *m) : m_m(m) { ++m->querem; m->tranca.lock(); --m->querem; } ~Trava() { m_m->tranca.unlock(); } Miolo *m_m; };       // quem lê ou marca passa na frente de quem desenha

struct Letra { QRectF r; QString c; int palavra = 0, linha = 0; bool espaco = false; };
struct Marca {
    enum Tipo { Realce, Texto, Tinta }; Tipo tipo = Realce; int pagina = 0; QString nome; QColor cor; QList<QPolygonF> quadros; QList<QVector<QPointF>> tracos; QRectF caixa; QString texto; double tam = 13, grossura = 1.6; int estilo = 0;
    bool operator==(const Marca &) const = default;
};

class Documento : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int id READ id CONSTANT)
    Q_PROPERTY(QString caminho READ caminho NOTIFY abriu)
    Q_PROPERTY(QString nome READ nome NOTIFY abriu)
    Q_PROPERTY(int paginas READ paginas NOTIFY abriu)
    Q_PROPERTY(QString estado READ estado NOTIFY abriu)              // vazio, senha, ruim, aberto
    Q_PROPERTY(QVariantList sumario READ sumario NOTIFY abriu)
    Q_PROPERTY(bool podeMarcar READ podeMarcar NOTIFY abriu)
    Q_PROPERTY(bool podeCopiar READ podeCopiar NOTIFY abriu)
    Q_PROPERTY(bool temFormulario READ temFormulario NOTIFY abriu)
    Q_PROPERTY(bool assinado READ assinado NOTIFY abriu)             // assinatura digital: salvar marcas nele a invalida
    Q_PROPERTY(bool mudado READ mudado NOTIFY mudouEstado)
    Q_PROPERTY(bool podeDesfazer READ podeDesfazer NOTIFY mudouEstado)
    Q_PROPERTY(bool podeRefazer READ podeRefazer NOTIFY mudouEstado)
    Q_PROPERTY(int giro READ giro NOTIFY girou)
    Q_PROPERTY(bool temSelecao READ temSelecao NOTIFY selecaoMudou)
    Q_PROPERTY(QString procurado READ procurado NOTIFY achadosMudaram)
    Q_PROPERTY(int achados READ achados NOTIFY achadosMudaram)
    Q_PROPERTY(int achado READ achado NOTIFY achadosMudaram)
    Q_PROPERTY(bool procurando READ procurando NOTIFY achadosMudaram)
public:
    explicit Documento(QObject *pai = nullptr); ~Documento() override;
    static std::shared_ptr<Miolo> miolo(int id);
    int id() const { return m_id; } QString caminho() const { return m_caminho; } QString nome() const; int paginas() const { return m_m ? int(m_m->tamanhos.size()) : 0; } QString estado() const { return m_estado; }
    QVariantList sumario() const { return m_sumario; } bool podeMarcar() const { return m_podeMarcar; } bool podeCopiar() const { return m_podeCopiar; } bool temFormulario() const { return m_form; } bool assinado() const { return m_assinado; }
    bool mudado() const { return m_passo != m_salvo; } bool podeDesfazer() const { return m_passo > 0; } bool podeRefazer() const { return m_passo < m_feitos.size(); } int giro() const { return m_giro; }
    bool temSelecao() const { return m_a.p >= 0 && m_b.p >= 0 && (m_a.p != m_b.p || m_a.i != m_b.i); } QString procurado() const { return m_procurado; } int achados() const { return m_total; } int achado() const { return m_atual; } bool procurando() const { return m_procurando; }

    Q_INVOKABLE void abrir(const QString &caminho, const QString &senha = {});
    Q_INVOKABLE QVariantMap medidas() const;                                  // {l: [largura…], a: [altura…]} em pontos, já giradas
    Q_INVOKABLE int rev(int p) const { return m_rev.value(p); }
    Q_INVOKABLE void girar(int quartos = 3);
    // texto. x e y: 0 a 1 dentro da página, como ela aparece
    Q_INVOKABLE QString oQue(int p, double x, double y);                      // "", texto, link, marca, objeto
    Q_INVOKABLE void comecar(int p, double x, double y); Q_INVOKABLE void levar(int p, double x, double y); Q_INVOKABLE void palavra(int p, double x, double y); Q_INVOKABLE void linha(int p, double x, double y);
    Q_INVOKABLE void largar() { if (m_a.p < 0) return; m_a = m_b = {}; Q_EMIT selecaoMudou(); } Q_INVOKABLE void tudo();
    Q_INVOKABLE QVariantList riscos(int p); Q_INVOKABLE QString textoEscolhido(); Q_INVOKABLE void copiar();
    Q_INVOKABLE QVariantMap link(int p, double x, double y);
    Q_INVOKABLE void procurar(const QString &t); Q_INVOKABLE QVariantList achadosEm(int p) const; Q_INVOKABLE QVariantMap irAchado(bool voltar, int daPagina = -1);
    // marcas
    Q_INVOKABLE bool marcar(const QColor &cor); Q_INVOKABLE QVariantMap marcaEm(int p, double x, double y); Q_INVOKABLE void mudarMarca(int p, const QString &nome, const QVariantMap &o); Q_INVOKABLE void apagarMarca(int p, const QString &nome);
    Q_INVOKABLE QVariantMap pegar(int p, double x, double y);                 // tira o texto ou a assinatura da página para mexer
    Q_INVOKABLE void soltar(const QVariantMap &o);                            // devolve (ou põe, se é novo); texto vazio ou apagar = sai de vez
    Q_INVOKABLE void desfazer(); Q_INVOKABLE void refazer();
    // formulário
    Q_INVOKABLE QVariantList campos(int p); Q_INVOKABLE void preencher(int p, int id, const QVariant &valor);
    Q_INVOKABLE bool salvar(const QString &caminho = {}); Q_INVOKABLE QString paraImprimir();
Q_SIGNALS:
    void abriu(); void mudouEstado(); void girou(); void selecaoMudou(); void achadosMudaram(); void paginaMudou(int p); void aviso(const QString &t);
private:
    struct Ponto { int p = -1; int i = 0; }; struct Feito { int tipo; Marca antes, depois; bool tinha = false, ficou = false; int pagina = 0, campo = 0; QVariant v0, v1; };
    struct Folha { bool lida = false; QList<Letra> l; QList<QPair<QRectF, QVariantMap>> links; bool marcasLidas = false; QList<Marca> marcas; };
    Folha &folha(int p); const QList<Marca> &marcas(int p); QPointF paraDentro(double x, double y) const; QRectF paraFora(const QRectF &r) const; int perto(int p, QPointF q, bool depois); QList<QRectF> linhas(int p); QPair<int, int> trecho(int p) const;
    void por(const Marca &m); void tirar(int p, const QString &nome); void fez(const Feito &f); void redesenhar(int p); void valor(int p, int id, const QVariant &v); QVariantMap paraQml(const Marca &m) const; void lerSumario();
    std::shared_ptr<Miolo> m_m; int m_id; QString m_caminho, m_estado = QStringLiteral("vazio"), m_procurado; QByteArray m_senha; QVariantList m_sumario; bool m_podeMarcar = false, m_podeCopiar = false, m_form = false, m_assinado = false, m_procurando = false; int m_giro = 0, m_total = 0, m_atual = -1, m_vez = 0;
    QHash<int, int> m_rev; QHash<int, Folha> m_folhas; Ponto m_a, m_b; QHash<int, QList<QRectF>> m_achados; QList<Feito> m_feitos; int m_passo = 0, m_salvo = 0; Marca m_pega; bool m_temPega = false; std::shared_ptr<std::atomic<int>> m_busca;
};

class Janelas : public QAbstractListModel
{
    Q_OBJECT
public:
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : int(l.size()); }
    QVariant data(const QModelIndex &i, int r) const override { return r == Qt::UserRole && i.isValid() && i.row() < l.size() ? QVariant::fromValue(l[i.row()]) : QVariant(); }
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole, "documento"}}; }
    void por(Documento *d) { beginInsertRows({}, int(l.size()), int(l.size())); l << d; endInsertRows(); }
    void tirar(Documento *d) { const int i = int(l.indexOf(d)); if (i < 0) return; beginRemoveRows({}, i, i); l.removeAt(i); endRemoveRows(); d->deleteLater(); }
    QList<Documento *> l;
};

// o que vale para todos: janelas, últimos abertos, onde parou em cada um, assinaturas guardadas
class Leitor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QAbstractListModel *janelas READ janelas CONSTANT)
    Q_PROPERTY(QVariantList recentes READ recentes NOTIFY recentesMudaram)
    Q_PROPERTY(QVariantList assinaturas READ assinaturas NOTIFY assinaturasMudaram)
    Q_PROPERTY(bool temCelular READ temCelular CONSTANT)
public:
    explicit Leitor(QObject *pai = nullptr);
    QAbstractListModel *janelas() { return &m_j; } QVariantList recentes() const; QVariantList assinaturas() const { return m_ass; } bool temCelular() const;
    Q_INVOKABLE void abrir(const QStringList &caminhos, Documento *aqui = nullptr); Q_INVOKABLE void vazia(); Q_INVOKABLE void fechou(Documento *d) { m_j.tirar(d); }
    Q_INVOKABLE QVariantMap lembrado(const QString &c) const { return m_lembra.value(c).toMap(); } Q_INVOKABLE void lembrar(const QString &c, const QVariantMap &o); Q_INVOKABLE void esquecer(const QString &c);
    Q_INVOKABLE void guardarAssinatura(const QVariantMap &a); Q_INVOKABLE void apagarAssinatura(int i);
    Q_INVOKABLE void copiarArquivo(const QString &c) const; Q_INVOKABLE void enviarPorEmail(const QString &c); Q_INVOKABLE void enviarAoCelular(const QString &c); Q_INVOKABLE void mostrarNaPasta(const QString &c) const;
Q_SIGNALS:
    void recentesMudaram(); void assinaturasMudaram(); void trazer(Documento *d); void aviso(const QString &t);
private:
    Janelas m_j; QVariantMap m_lembra; QVariantList m_ass; QTimer m_grava; static QString pasta();
};
