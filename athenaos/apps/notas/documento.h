#pragma once
// O texto da nota: um QTextDocument só (seleção, desfazer e copiar funcionam na nota inteira) com linhas de vários tipos.
// Círculos das tarefas, bolinhas das listas, fotos, desenhos e gravações são desenhados por cima, na tela (NotaAberta.qml),
// nos lugares que "marcas" diz. O que fica guardado é Markdown comum.
#include <QColor>
#include <QObject>
#include <QPointer>
#include <QQuickTextDocument>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QTimer>
#include <QVariantList>

class Realce;
class QTextTable;

class Documento : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *alvo READ alvo WRITE setAlvo NOTIFY alvoMudou)
    Q_PROPERTY(QVariantList marcas READ marcas NOTIFY marcasMudaram)
    Q_PROPERTY(QColor corSuave MEMBER m_corSuave WRITE setCorSuave NOTIFY coresMudaram)
    Q_PROPERTY(QColor corLink MEMBER m_corLink WRITE setCorLink NOTIFY coresMudaram)
    Q_PROPERTY(QString procurar READ procurar WRITE setProcurar NOTIFY coresMudaram)
    Q_PROPERTY(bool semTitulo READ semTitulo NOTIFY marcasMudaram)
    Q_PROPERTY(bool vazia READ vazia NOTIFY marcasMudaram)
public:
    enum Tipo { Paragrafo, Titulo, Subtitulo, Ponto, Numero, Tarefa, Feita, Anexo };
    Q_ENUM(Tipo)
    enum Propriedade { TipoDaLinha = 0x100000 + 71, Arquivo, Legenda };

    explicit Documento(QObject *pai = nullptr);
    QQuickTextDocument *alvo() const { return m_alvo; }
    void setAlvo(QQuickTextDocument *a);
    QVariantList marcas() const { return m_marcas; }
    void setCorSuave(const QColor &c);
    void setCorLink(const QColor &c);
    QString procurar() const { return m_procurar; }
    void setProcurar(const QString &t);
    bool semTitulo() const { return m_semTitulo; }
    bool vazia() const { return m_vazia; }

    Q_INVOKABLE void carregar(const QString &markdown);
    Q_INVOKABLE QString markdown() const;
    Q_INVOKABLE QString titulo() const;
    // teclas que a nota trata do jeito dela (Enter numa tarefa, apagar no começo da linha, "- " vira lista); verdadeiro = tratada
    Q_INVOKABLE bool tecla(int tecla, int mods, const QString &texto, int de, int ate);
    Q_INVOKABLE void alternar(int tipo, int de, int ate);
    Q_INVOKABLE void marcar(int bloco);                                 // tarefa feita ou por fazer
    Q_INVOKABLE void letra(const QString &qual, int de, int ate);       // negrito, italico, riscado
    Q_INVOKABLE QVariantMap estado(int de, int ate) const;              // o que está ligado onde está o cursor
    Q_INVOKABLE void porAnexo(const QString &arquivo, const QString &legenda, int de, int ate);
    Q_INVOKABLE void trocarAnexo(const QString &velho, const QString &novo);
    Q_INVOKABLE void tirarAnexo(int bloco);
    Q_INVOKABLE void porTabela(int linhas, int colunas, int de, int ate);
    Q_INVOKABLE void mexerTabela(const QString &como, int pos);         // linha, coluna, tirarLinha, tirarColuna, tirarTabela
    Q_INVOKABLE QVariantMap trecho(int de, int ate) const;               // o selecionado: {md, texto}
    Q_INVOKABLE void colarNota(const QString &markdown, int de, int ate);  // o que foi copiado de uma nota, com tarefas, listas, tabelas e fotos
    Q_INVOKABLE void colarTexto(const QString &texto, int de, int ate);
    Q_INVOKABLE QString linkEm(int pos) const;
    Q_INVOKABLE QString textoPuro() const;
    Q_INVOKABLE void limparDesfazer();
    // a nota montada para papel (PDF), com as fotos de verdade; "pega" devolve a imagem de um anexo
    static QString html(const QString &markdown, bool semTitulo = false);

Q_SIGNALS:
    void alvoMudou();
    void marcasMudaram();
    void coresMudaram();
    void mudou();                       // a pessoa mexeu (não vale o carregar)
    void irPara(int posicao);

private:
    QTextDocument *doc() const { return m_alvo ? m_alvo->textDocument() : nullptr; }
    static QTextBlockFormat formato(int tipo);
    static QString markdownDe(const QTextDocument *d);
    static QString textoDe(const QTextDocument *d);
    static int tipoDe(const QTextBlock &b) { return b.blockFormat().intProperty(TipoDaLinha); }
    static QTextTable *tabelaEm(QTextDocument *d, int pos);
    void montar(QTextCursor &c, const QStringList &linhas, bool primeira, bool vazia = false);
    void inserirAnexo(QTextCursor &c, const QString &arquivo, const QString &legenda);
    static void inserirLinha(QTextCursor &c, const QString &texto);
    static QString linhaMarkdown(const QTextBlock &b);
    void montarTabela(QTextCursor &c, const QStringList &linhas);
    void tabelaBonita(QTextTable *t);
    void chegou(int pos, int tirou, int pos2);
    void arrumar();
    void verMarcas(bool sempre = false);

    QPointer<QQuickTextDocument> m_alvo;
    Realce *m_realce = nullptr;
    QVariantList m_marcas;
    QColor m_corSuave = QColor(28, 31, 38, 163), m_corLink = QColor(0x34, 0x78, 0xF6);
    QString m_procurar;
    QTimer m_depois, m_arruma;
    bool m_carregando = false, m_semTitulo = true, m_vazia = true;
    // negrito/itálico pedido sem nada selecionado: vale para a próxima letra
    int m_pendNegrito = -1, m_pendItalico = -1, m_pendRiscado = -1, m_novoDe = -1, m_novoAte = -1;
};
