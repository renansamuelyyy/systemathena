#pragma once
// O editor: guarda a receita, mostra a prévia e salva (a original fica guardada e dá para voltar a ela).
#include <QImage>
#include <QPointer>
#include <QQuickItem>
#include <QTimer>
#include "biblioteca.h"
#include "receita.h"

class Editor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int foto READ foto NOTIFY abriu)
    Q_PROPERTY(bool pronto READ pronto NOTIFY abriu)
    Q_PROPERTY(bool salvando READ salvando NOTIFY salvandoMudou)
    Q_PROPERTY(bool mudou READ mudou NOTIFY receitaMudou)              // há algo para salvar
    Q_PROPERTY(bool temEdicao READ temEdicao NOTIFY receitaMudou)      // diferente da original
    Q_PROPERTY(bool guardaOriginal READ guardaOriginal NOTIFY abriu)   // salva no mesmo arquivo (senão, cria um .jpg ao lado)
    Q_PROPERTY(bool podeDesfazer READ podeDesfazer NOTIFY receitaMudou)
    Q_PROPERTY(bool podeRefazer READ podeRefazer NOTIFY receitaMudou)
    Q_PROPERTY(double expo READ expo WRITE setExpo NOTIFY receitaMudou)
    Q_PROPERTY(double cont READ cont WRITE setCont NOTIFY receitaMudou)
    Q_PROPERTY(double sat READ sat WRITE setSat NOTIFY receitaMudou)
    Q_PROPERTY(double temp READ temp WRITE setTemp NOTIFY receitaMudou)
    Q_PROPERTY(int filtro READ filtro WRITE setFiltro NOTIFY receitaMudou)
    Q_PROPERTY(double nivel READ nivel WRITE setNivel NOTIFY receitaMudou)
    Q_PROPERTY(QRectF corte READ corte WRITE setCorte NOTIFY receitaMudou)
    Q_PROPERTY(QSizeF virada READ virada NOTIFY receitaMudou)          // tamanho da foto virada, sem corte
    Q_PROPERTY(QSizeF cortada READ cortada NOTIFY receitaMudou)
    Q_PROPERTY(QVariantList textos READ textos NOTIFY receitaMudou)
    Q_PROPERTY(int nRetoques READ nRetoques NOTIFY receitaMudou)
public:
    explicit Editor(Biblioteca *b, QObject *pai = nullptr);
    int foto() const { return m_id; }
    bool pronto() const { return !m_base.isNull(); }
    bool salvando() const { return m_salvando; }
    bool mudou() const { return m_r.json() != m_salva.json(); }
    bool temEdicao() const { return !m_r.neutra(); }
    bool guardaOriginal() const { return m_mesmo; }
    bool podeDesfazer() const { return m_passo > 0; }
    bool podeRefazer() const { return m_passo + 1 < m_passos.size(); }
    double expo() const { return m_r.expo; } double cont() const { return m_r.cont; } double sat() const { return m_r.sat; } double temp() const { return m_r.temp; }
    int filtro() const { return m_r.filtro; } double nivel() const { return m_r.nivel; } QRectF corte() const { return m_r.corte; }
    void setExpo(double v) { trocar(m_r.expo, v); } void setCont(double v) { trocar(m_r.cont, v); } void setSat(double v) { trocar(m_r.sat, v); } void setTemp(double v) { trocar(m_r.temp, v); }
    void setFiltro(int v) { if (v != m_r.filtro) { m_r.filtro = v; mexeu(true); } }
    void setNivel(double v) { trocar(m_r.nivel, v); }
    void setCorte(const QRectF &c);
    QSizeF virada() const { return tamanhoVirado(m_base.size(), m_r); }
    QSizeF cortada() const { const QSizeF v = virada(); return {v.width() * m_r.corte.width(), v.height() * m_r.corte.height()}; }
    QVariantList textos() const;
    int nRetoques() const { return m_r.retoques.size(); }

    Q_INVOKABLE void abrir(int id);
    Q_INVOKABLE void fechar();
    Q_INVOKABLE void passo();                         // fim de um gesto (soltou o controle): entra no desfazer
    Q_INVOKABLE void desfazer();
    Q_INVOKABLE void refazer();
    Q_INVOKABLE void zerar();                         // volta à original (na tela; grava só ao salvar)
    Q_INVOKABLE void melhorarSozinho();
    Q_INVOKABLE void girar(int quartos);
    Q_INVOKABLE void espelhar();
    Q_INVOKABLE void retoque(const QVariantList &pontos, double raio);      // em coordenadas da foto mostrada (0 a 1)
    Q_INVOKABLE void tirarRetoque();                 // o último
    Q_INVOKABLE int porTexto(const QString &t);
    Q_INVOKABLE void mudarTexto(int i, const QVariantMap &m, bool fim);
    Q_INVOKABLE void tirarTexto(int i);
    Q_INVOKABLE void salvar();
    Q_INVOKABLE void voltarAOriginal(int id);         // no arquivo, na hora
    Q_INVOKABLE QString miniFiltro(int i) const { return QStringLiteral("image://filtro/%1/%2").arg(m_versaoBase).arg(i); }

    // para a prévia e as miniaturas dos filtros
    QImage previa(bool antes, bool semCorte, bool semTexto) const;
    QImage comFiltro(int i) const;

Q_SIGNALS:
    void abriu();
    void receitaMudou();
    void salvandoMudou();
    void salvou(int id);
    void falhou(const QString &motivo);

private:
    void trocar(double &a, double v) { if (a != v) { a = v; mexeu(false); } }
    void mexeu(bool fim);
    void refazerRetoques();
    Biblioteca *m_b;
    int m_id = -1, m_pedido = 0, m_versaoBase = 0;
    QString m_caminho, m_origem;          // o arquivo e de onde a edição parte (a original, se já foi editada)
    QImage m_base, m_retocada;            // foto reduzida para a prévia; com os retoques já feitos
    Receita m_r, m_salva;
    QList<Receita> m_passos;
    int m_passo = 0;
    bool m_salvando = false, m_mesmo = true;
};

// a foto editada na tela (textura feita da mesma conta que salva)
class Previa : public QQuickItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(Editor *editor READ editor WRITE setEditor NOTIFY editorMudou)
    Q_PROPERTY(bool antes MEMBER m_antes NOTIFY opcaoMudou)            // sem a edição (lado "Antes")
    Q_PROPERTY(bool semCorte MEMBER m_semCorte NOTIFY opcaoMudou)      // na aba Cortar aparece a foto toda
public:
    explicit Previa(QQuickItem *pai = nullptr);
    Editor *editor() const { return m_e; }
    void setEditor(Editor *e);
Q_SIGNALS:
    void editorMudou();
    void opcaoMudou();
protected:
    QSGNode *updatePaintNode(QSGNode *n, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &a, const QRectF &b) override { QQuickItem::geometryChange(a, b); update(); }
private:
    QPointer<Editor> m_e;
    bool m_antes = false, m_semCorte = false, m_suja = true;
};
