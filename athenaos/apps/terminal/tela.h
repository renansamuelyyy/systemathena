#pragma once
// Tela: um terminal inteiro (o processo, as letras e o que já rolou). Quem entende os códigos do terminal é a libvterm; aqui fica o resto.
#include <QColor>
#include <QElapsedTimer>
#include <QFont>
#include <QHash>
#include <QList>
#include <QQuickPaintedItem>
#include <QRawFont>
#include <QSocketNotifier>
#include <QStringList>
#include <QTimer>
#include <vterm.h>

struct Cel { char32_t c = 0, junto = 0; QRgb fg = 0, bg = 0; quint8 at = 0, larg = 1; };      // bg 0 = o fundo da janela; at: 1 negrito, 2 itálico, 4 sublinhado, 8 riscado, 16 escondido
struct Linha { QList<Cel> c; bool segue = false; };                                             // segue = a próxima linha é continuação desta

class Tela : public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(QString pasta READ pasta NOTIFY mudouProcesso)
    Q_PROPERTY(QString titulo READ titulo NOTIFY mudouProcesso)            // nome da pasta, ou do programa quando está na pasta pessoal
    Q_PROPERTY(QString rodando READ rodando NOTIFY mudouProcesso)          // programa na frente ("" = só o prompt)
    Q_PROPERTY(bool demorado READ demorado NOTIFY mudouProcesso)           // comando comum (não um editor, ssh…) há mais de 3 segundos
    Q_PROPERTY(int ha READ ha NOTIFY mudouProcesso)
    Q_PROPERTY(bool temSelecao READ temSelecao NOTIFY selecaoMudou)
    Q_PROPERTY(bool tomada READ tomada NOTIFY mudouProcesso)               // um programa de tela cheia (nano, htop) está usando
    Q_PROPERTY(int tamanho READ tamanho WRITE setTamanho NOTIFY tamanhoMudou)
    Q_PROPERTY(double rolado READ rolado WRITE setRolado NOTIFY roladoMudou)      // px acima do fim
    Q_PROPERTY(double rolavel READ rolavel NOTIFY roladoMudou)
    Q_PROPERTY(int achados READ achados NOTIFY acharMudou)
    Q_PROPERTY(int achado READ achado NOTIFY acharMudou)
    Q_PROPERTY(bool acabou READ acabou NOTIFY mudouProcesso)
    Q_PROPERTY(QString link READ link NOTIFY linkMudou)
public:
    explicit Tela(QQuickItem *pai = nullptr); ~Tela() override;
    void paint(QPainter *p) override;
    QString pasta() const { return m_pasta; } QString titulo() const; QString rodando() const { return m_roda; } bool demorado() const { return m_demora; } int ha() const { return m_roda.isEmpty() ? 0 : int(m_desde.elapsed() / 1000); } bool temSelecao() const { return m_sel && (m_a.l != m_b.l || m_a.c != m_b.c); } bool tomada() const { return m_alt; }
    int tamanho() const { return m_tam; } void setTamanho(int t); double rolado() const { return m_rolado; } void setRolado(double r); double rolavel() const { return m_alt ? 0 : m_velhas.size() * m_ah; } int achados() const { return int(m_achados.size()); } int achado() const { return m_achado; } bool acabou() const { return m_fd < 0 && m_comecou; } QString link() const { return m_link; }
    Q_INVOKABLE void iniciar(const QString &pasta, const QStringList &comando = {});
    Q_INVOKABLE void escrever(const QString &t); Q_INVOKABLE void colar(bool primaria = false); Q_INVOKABLE void colarTexto(const QString &t); Q_INVOKABLE bool copiar(); Q_INVOKABLE QString escolhido() const; Q_INVOKABLE void escolherTudo(); Q_INVOKABLE void largar(); Q_INVOKABLE void limpar();
    Q_INVOKABLE void parar(bool forca); Q_INVOKABLE void procurar(const QString &t); Q_INVOKABLE void proximo(bool voltar); Q_INVOKABLE void acabarProcura();
    QVariant inputMethodQuery(Qt::InputMethodQuery q) const override;
Q_SIGNALS:
    void mudouProcesso(); void selecaoMudou(); void tamanhoMudou(); void roladoMudou(); void acharMudou(); void linkMudou(); void terminou(int codigo, bool rapido); void sino(); void menu(double x, double y); void focou(); void zoom(int passo); void feito(const QString &nome, int segundos, int codigo); void usou();
protected:
    void geometryChange(const QRectF &n, const QRectF &a) override; void keyPressEvent(QKeyEvent *e) override; void inputMethodEvent(QInputMethodEvent *e) override; void mousePressEvent(QMouseEvent *e) override; void mouseMoveEvent(QMouseEvent *e) override; void mouseReleaseEvent(QMouseEvent *e) override; void mouseDoubleClickEvent(QMouseEvent *e) override; void hoverMoveEvent(QHoverEvent *e) override; void hoverLeaveEvent(QHoverEvent *) override; void wheelEvent(QWheelEvent *e) override; void touchEvent(QTouchEvent *e) override; void focusInEvent(QFocusEvent *e) override; void focusOutEvent(QFocusEvent *e) override; void itemChange(ItemChange c, const ItemChangeData &d) override;
private:
    struct Pt { qint64 l = 0; int c = 0; bool operator<(const Pt &o) const { return l < o.l || (l == o.l && c < o.c); } }; struct Achado { qint64 l; int c, n; };
    void ler(); void mandar(const QByteArray &b); void medirFonte(); void ajustar(); void olharProcesso(); void fimDoProcesso(); Cel celula(const VTermScreenCell &c) const; Linha linha(qint64 i) const; qint64 primeira() const { return m_perdidas; } qint64 total() const { return m_perdidas + m_velhas.size() + m_lin; } Pt em(const QPointF &p, bool meio) const; QString textoDe(const Linha &l) const; void aumentar(); void mostrarFim(); QPair<Pt, Pt> trecho() const; bool ratoDoPrograma(Qt::KeyboardModifiers m) const { return m_rato && !(m & Qt::ShiftModifier) && m_rolado == 0; } QString enderecoEm(const QPointF &p, int *c0 = nullptr, int *c1 = nullptr, qint64 *l = nullptr) const; void refazAchados(); void desenharCaixa(QPainter *p, char32_t c, const QRectF &r, QRgb cor) const;
    static int cDano(VTermRect, void *u); static int cCursor(VTermPos p, VTermPos, int v, void *u); static int cProp(VTermProp p, VTermValue *v, void *u); static int cSino(void *u); static int cGuardar(int n, const VTermScreenCell *c, void *u); static int cVoltar(int n, VTermScreenCell *c, void *u); static int cLimpou(void *u); static int cOsc(int n, VTermStringFragment f, void *u); static int cArea(VTermSelectionMask m, VTermStringFragment f, void *u);
    VTerm *m_vt = nullptr; VTermScreen *m_scr = nullptr; VTermState *m_est = nullptr; int m_fd = -1; pid_t m_pid = -1; QSocketNotifier *m_ouve = nullptr; QByteArray m_fila; QSocketNotifier *m_escreve = nullptr;
    QList<Linha> m_velhas; qint64 m_perdidas = 0; int m_col = 80, m_lin = 24; double m_lc = 9, m_ah = 26, m_base = 0; int m_tam = 15; QFont m_fonte; QRawFont m_rf[4]; mutable QHash<char32_t, quint32> m_gl[4];
    // dedo: deslizar rola (e continua um pouco ao soltar); um toque é um clique
    QTimer m_embalo; double m_dedoY = 0, m_dedoV = 0; bool m_dedoRola = false; QElapsedTimer m_dedoT; void rolarDedo(const QPointF &p, double dy);
    VTermPos m_cur{0, 0}; bool m_curVe = true, m_curPisca = true, m_curAceso = true, m_alt = false, m_comecou = false, m_demora = false, m_conversou = false, m_sel = false, m_arrasta = false, m_focoRel = false, m_script = false; int m_curForma = 3, m_rato = 0, m_cliques = 0, m_ultimoCod = -1; char m_modo = 'c'; Pt m_a, m_b, m_a0, m_b0; double m_rolado = 0; QTimer m_pisca, m_olha, m_tam2, m_anda, m_acha; QElapsedTimer m_clique, m_desde, m_vida; QPointF m_ultimo; QString m_pasta, m_roda, m_buscado, m_link, m_pre, m_osc52; pid_t m_grupo = 0; QList<Achado> m_achados; int m_achado = -1; Pt m_l0, m_l1; QByteArray m_oscs; double m_restoRoda = 0;
};
