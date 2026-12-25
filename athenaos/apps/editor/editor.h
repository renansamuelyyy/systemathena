#pragma once
// Pagina: uma aba do Editor. Lê e grava o arquivo do jeito que ele veio (acentos e fim de linha), colore código, sublinha palavra errada,
// acha e troca, e guarda um rascunho para o que não foi salvo não se perder.
#include <QAbstractListModel>
#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QQuickTextDocument>
#include <QStringConverter>
#include <QSet>
#include <QSyntaxHighlighter>
#include <QTextBlock>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <memory>

namespace KSyntaxHighlighting { class SyntaxHighlighter; class Repository; class Definition; }
namespace Sonnet { class Speller; }
class Editor;

struct Erros : QTextBlockUserData { QList<QPair<int, int>> l; };        // palavras erradas da linha (a tela desenha os pontinhos)
class Prosa : public QSyntaxHighlighter      // texto comum e Markdown: palavra errada, títulos e negrito
{
    Q_OBJECT
public:
    Prosa(QObject *pai, Editor *e) : QSyntaxHighlighter(pai), m_e(e) {}
    bool markdown = false, corrigir = true; QColor suave, link; int escrevendo = -1;      // onde a pessoa está escrevendo: palavra pela metade não é erro
Q_SIGNALS:
    void riscou();
protected:
    void highlightBlock(const QString &t) override;
private:
    Editor *m_e;
};

class Pagina : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *alvo READ alvo WRITE setAlvo NOTIFY alvoMudou)
    Q_PROPERTY(QString nome READ nome NOTIFY nomeMudou)
    Q_PROPERTY(QString caminho READ caminho NOTIFY nomeMudou)
    Q_PROPERTY(bool mudado READ mudado NOTIFY mudadoMudou)
    Q_PROPERTY(bool codigo READ codigo NOTIFY tipoMudou)                // letra de código, números das linhas
    Q_PROPERTY(QString linguagem READ linguagem NOTIFY tipoMudou)
    Q_PROPERTY(QString resumo READ resumo NOTIFY contou)                // "84 palavras, menos de 1 minuto de leitura"
    Q_PROPERTY(int linhas READ linhas NOTIFY contou)
    Q_PROPERTY(bool soLeitura READ soLeitura NOTIFY nomeMudou)
    Q_PROPERTY(QString motivo READ motivo NOTIFY nomeMudou)             // por que só leitura
    Q_PROPERTY(bool mudouPorFora READ mudouPorFora NOTIFY porForaMudou)
    Q_PROPERTY(QString procurar READ procurar WRITE setProcurar NOTIFY acharMudou)
    Q_PROPERTY(bool igual READ igual WRITE setIgual NOTIFY acharMudou)  // diferenciar maiúsculas
    Q_PROPERTY(bool inteira READ inteira WRITE setInteira NOTIFY acharMudou)
    Q_PROPERTY(int achados READ achados NOTIFY acharMudou)
    Q_PROPERTY(QString formato READ formato NOTIFY nomeMudou)
public:
    explicit Pagina(Editor *e);
    ~Pagina() override;
    QQuickTextDocument *alvo() const { return m_alvo; } void setAlvo(QQuickTextDocument *a);
    QString nome() const; QString caminho() const { return m_caminho; }
    bool mudado() const { return m_mudado; } bool codigo() const { return m_codigo; } QString linguagem() const { return m_ling; }
    QString resumo() const { return m_resumo; } int linhas() const { return doc() ? doc()->blockCount() : 1; }
    bool soLeitura() const { return !m_motivo.isEmpty(); } QString motivo() const { return m_motivo; } bool mudouPorFora() const { return m_porFora; }
    QString procurar() const { return m_procurar; } void setProcurar(const QString &t); bool igual() const { return m_igual; } void setIgual(bool i); bool inteira() const { return m_inteira; } void setInteira(bool i);
    int achados() const { return int(m_achados.size()); }
    QString formato() const;
    bool vazio() const { return m_caminho.isEmpty() && !m_mudado && (!doc() || doc()->isEmpty()); }

    bool lerArquivo(const QString &c); void comecar(const QString &c); void lerRascunho(const QString &r, const QString &caminho); QString rascunho() const { return m_rascunho; }
    Q_INVOKABLE bool guardar(const QString &caminho = {});              // vazio = o mesmo arquivo; falso = precisa perguntar onde
    Q_INVOKABLE void guardarComSenha();
    Q_INVOKABLE void recarregar();
    Q_INVOKABLE void ficarComOMeu() { m_porFora = false; Q_EMIT porForaMudou(); }
    Q_INVOKABLE QString nomeSugerido() const;
    Q_INVOKABLE QVariantList acharEntre(int de, int ate) const;         // [{de, ate}] do que aparece na tela
    Q_INVOKABLE QVariantList errosEntre(int de, int ate) const;
    Q_INVOKABLE int proximo(int pos, bool voltar) const;                // índice do achado a partir desta posição
    Q_INVOKABLE QVariantMap achado(int i) const;
    Q_INVOKABLE void trocarEste(int i, const QString &por);
    Q_INVOKABLE int trocarTodos(const QString &por);
    Q_INVOKABLE int vezesDe(const QString &palavra) const;
    Q_INVOKABLE int linhaDe(int pos) const { return doc() ? doc()->findBlock(pos).blockNumber() + 1 : 1; }
    Q_INVOKABLE int colunaDe(int pos) const;
    Q_INVOKABLE int posDaLinha(int n) const;
    Q_INVOKABLE QVariantList numeros(double de, double ate) const;      // [{n, y, h}] das linhas na tela
    Q_INVOKABLE bool tecla(int k, int mods, int de, int ate);           // Enter que mantém o recuo, Tab numa seleção
    Q_INVOKABLE QVariantMap palavraEm(int pos) const;                   // {de, ate, palavra, errada, sugestoes}
    Q_INVOKABLE void trocarPalavra(int de, int ate, const QString &por);
    Q_INVOKABLE void ignorar(const QString &palavra);
    Q_INVOKABLE void cursorEm(int pos);
    Q_INVOKABLE QVariantMap paraPdf(const QString &destino = {}) const; // {caminho, paginas}
    Q_INVOKABLE void vestir();                                          // entrelinha, cores e corretor, conforme as opções
Q_SIGNALS:
    void alvoMudou(); void nomeMudou(); void mudadoMudou(); void tipoMudou(); void contou(); void porForaMudou(); void acharMudou(); void riscou(); void lido(); void selecionar(int de, int ate); void aviso(const QString &t);
private:
    QTextDocument *doc() const { return m_alvo ? m_alvo->textDocument() : nullptr; }
    void por(const QString &t); void descobrirTipo(); void contar(); void acharTudo(); QByteArray emBytes(bool *perdeu) const; void vigiar(); void sabe(const QByteArray &d); void apagarRascunho();
    Editor *m_e; QPointer<QQuickTextDocument> m_alvo; QString m_caminho, m_ling, m_resumo, m_motivo, m_procurar, m_rascunho, m_espera, m_primeira; QStringConverter::Encoding m_cod = QStringConverter::Utf8; bool m_bom = false, m_antigo = false, m_crlf = false, m_mudado = false, m_codigo = false, m_porFora = false, m_igual = false, m_inteira = false, m_pondo = false, m_temEspera = false, m_grande = false;
    QList<QPair<int, int>> m_achados; QFileSystemWatcher m_vigia; QTimer m_conta, m_guarda, m_fora; QByteArray m_disco;      // resumo do que está no disco: só avisa se outro programa mudou mesmo
    Prosa *m_prosa = nullptr; KSyntaxHighlighting::SyntaxHighlighter *m_cores = nullptr;
};

// as abas, numa lista em que cada uma mantém o seu texto (e o desfazer) quando as outras entram, saem ou mudam de lugar
class Abas : public QAbstractListModel
{
    Q_OBJECT
public:
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : int(l.size()); }
    QVariant data(const QModelIndex &i, int r) const override { return r == Qt::UserRole && i.isValid() && i.row() < l.size() ? QVariant::fromValue(l[i.row()]) : QVariant(); }
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole, "pagina"}}; }
    void por(Pagina *p) { beginInsertRows({}, int(l.size()), int(l.size())); l << p; endInsertRows(); }
    Pagina *tirar(int i) { beginRemoveRows({}, i, i); Pagina *p = l.takeAt(i); endRemoveRows(); return p; }
    void mover(int de, int para) { beginMoveRows({}, de, de, {}, para > de ? para + 1 : para); l.move(de, para); endMoveRows(); }
    QList<Pagina *> l;
};

class Editor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QAbstractListModel *abas READ abas CONSTANT)
    Q_PROPERTY(int quantas READ quantas NOTIFY abasMudaram)
    Q_PROPERTY(int atual READ atual WRITE setAtual NOTIFY atualMudou)
    Q_PROPERTY(Pagina *pagina READ pagina NOTIFY atualMudou)          // a aba da frente
    Q_PROPERTY(QStringList recentes READ recentes NOTIFY recentesMudaram)
    Q_PROPERTY(QStringList semGuardar READ semGuardar NOTIFY semGuardarMudou)
    // Letra e tamanho
    Q_PROPERTY(QString letra READ letra WRITE setLetra NOTIFY gostoMudou)            // normal, serifa, codigo
    Q_PROPERTY(int tamanho READ tamanho WRITE setTamanho NOTIFY gostoMudou)
    Q_PROPERTY(bool larga READ larga WRITE setLarga NOTIFY gostoMudou)
    Q_PROPERTY(bool numeros READ numeros WRITE setNumeros NOTIFY gostoMudou)
    Q_PROPERTY(bool quebrar READ quebrar WRITE setQuebrar NOTIFY gostoMudou)
    Q_PROPERTY(bool corretor READ corretor WRITE setCorretor NOTIFY gostoMudou)
    Q_PROPERTY(bool escuro READ escuro WRITE setEscuro NOTIFY gostoMudou)
public:
    explicit Editor(QObject *pai = nullptr); ~Editor() override;
    QAbstractListModel *abas() { return &m_m; } int quantas() const { return int(m_m.l.size()); } Pagina *pagina() const { return m_m.l.value(m_atual); } Q_INVOKABLE Pagina *a(int i) const { return m_m.l.value(i); }
    int atual() const { return m_atual; } void setAtual(int i) { i = qBound(0, i, qMax(0, quantas() - 1)); if (i == m_atual) return; m_atual = i; Q_EMIT atualMudou(); }
    QStringList recentes() const { return m_recentes; } QStringList semGuardar() const { QStringList l; for (Pagina *t : m_m.l) if (t->mudado()) l << t->nome(); return l; }
    QString letra() const { return m_letra; } int tamanho() const { return m_tam; } bool larga() const { return m_larga; } bool numeros() const { return m_num; } bool quebrar() const { return m_quebrar; } bool corretor() const { return m_corretor; } bool escuro() const { return m_escuro; }
    void setLetra(const QString &l) { m_letra = l; gosto(); } void setTamanho(int t) { m_tam = qBound(10, t, 40); gosto(); } void setLarga(bool l) { m_larga = l; gosto(); } void setNumeros(bool n) { m_num = n; gosto(); } void setQuebrar(bool q) { m_quebrar = q; gosto(); } void setCorretor(bool c) { m_corretor = c; gosto(); } void setEscuro(bool e) { if (e == m_escuro) return; m_escuro = e; gosto(); }
    Q_INVOKABLE void nova(); Q_INVOKABLE void abrir(const QStringList &enderecos, bool criar = false); Q_INVOKABLE void fechar(int i); Q_INVOKABLE void mover(int de, int para);
    Q_INVOKABLE void esquecerRecentes(); Q_INVOKABLE bool existe(const QString &c) const; Q_INVOKABLE void copiar(const QString &t) const; Q_INVOKABLE void mostrarNaPasta(const QString &c) const; Q_INVOKABLE void sair();
    int trazerRascunhos();       // o que ficou sem guardar quando o computador desligou de repente
    void lembrar(const QString &c); KSyntaxHighlighting::Repository *cores(); Sonnet::Speller *speller(); QSet<QString> ignoradas; bool certa(const QString &p);
    static QString pastaRascunhos();
Q_SIGNALS:
    void abasMudaram(); void atualMudou(); void recentesMudaram(); void semGuardarMudou(); void gostoMudou(); void aviso(const QString &t); void trouxe(int quantos);
private:
    void gosto(); void ler(); Abas m_m; int m_atual = 0, m_tam = 18; QStringList m_recentes; QString m_letra = QStringLiteral("normal"); bool m_larga = false, m_num = true, m_quebrar = true, m_corretor = true, m_escuro = false; std::unique_ptr<KSyntaxHighlighting::Repository> m_cores; std::unique_ptr<Sonnet::Speller> m_sp; QHash<QString, bool> m_sei;
};
