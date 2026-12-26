#pragma once
// O mosaico: calcula onde fica cada foto (linhas justificadas, separadas por dia, ou quadradinhos) e entrega ao QML
// só as que estão na tela. Assim 20 mil fotos rolam tão leves quanto 20.
#include <QAbstractListModel>
#include <QRectF>
#include <QSet>
#include <vector>
#include "biblioteca.h"

class Grade : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString vista READ vista WRITE setVista NOTIFY vistaMudou)
    Q_PROPERTY(QString busca READ busca WRITE setBusca NOTIFY buscaMudou)
    Q_PROPERTY(QString modo READ modo WRITE setModo NOTIFY modoMudou)            // "dias" ou "tudo"
    Q_PROPERTY(qreal largura READ largura WRITE setLargura NOTIFY larguraMudou)
    Q_PROPERTY(qreal zoom READ zoom WRITE setZoom NOTIFY zoomMudou)              // 1 = o tamanho do desenho
    Q_PROPERTY(qreal altura READ altura NOTIFY refeita)
    Q_PROPERTY(int total READ total NOTIFY refeita)
    Q_PROPERTY(QVariantList marcas READ marcas NOTIFY refeita)                   // trilho do tempo
    Q_PROPERTY(QList<int> escolhidas READ escolhidas NOTIFY escolhidasMudou)
public:
    enum Papel { TipoP = Qt::UserRole + 1, XP, YP, WP, HP, IdP, TituloP, SubP, MiniP, VideoP, DuracaoP, FavoritaP, EscolhidaP, NomeP };
    explicit Grade(Biblioteca *b, QObject *pai = nullptr);

    int rowCount(const QModelIndex & = {}) const override { return m_ate - m_de; }
    QVariant data(const QModelIndex &i, int papel) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString vista() const { return m_vista; }
    void setVista(const QString &v);
    QString busca() const { return m_busca; }
    void setBusca(const QString &v);
    QString modo() const { return m_modo; }
    void setModo(const QString &v);
    qreal largura() const { return m_largura; }
    void setLargura(qreal v);
    qreal zoom() const { return m_zoom; }
    void setZoom(qreal v);
    qreal altura() const { return m_altura; }
    int total() const { return int(m_ids.size()); }
    QVariantList marcas() const { return m_marcas; }
    QList<int> escolhidas() const { return m_ordem; }

    Q_INVOKABLE void verEntre(qreal de, qreal ate);            // a parte que está na tela
    Q_INVOKABLE int idEm(int k) const { return k >= 0 && k < int(m_ids.size()) ? m_ids[k] : -1; }
    Q_INVOKABLE int indiceDe(int id) const;
    Q_INVOKABLE QRectF lugarDe(int id) const;                  // onde está no mosaico (vazio se não estiver)
    Q_INVOKABLE qreal alturaDe(const QString &chave) const;    // "2026-12", "2026"
    Q_INVOKABLE QString dataEm(qreal y) const;                 // "dezembro de 2026" (balão do trilho)
    Q_INVOKABLE int topoEm(qreal y) const;                     // a primeira foto visível (para não perder o lugar)
    Q_INVOKABLE void escolher(int id, bool sim);
    Q_INVOKABLE void escolherAte(int id);                      // Shift: da última escolhida até esta
    Q_INVOKABLE void escolherTodas();
    Q_INVOKABLE void escolherDentro(qreal x, qreal y, qreal w, qreal h, const QList<int> &base);   // arrastando um retângulo
    Q_INVOKABLE void largar();
    Q_INVOKABLE bool escolhida(int id) const { return m_sel.contains(id); }
    Q_INVOKABLE int vizinha(int id, int dx, int dy) const;     // setas do teclado

Q_SIGNALS:
    void vistaMudou();
    void buscaMudou();
    void modoMudou();
    void larguraMudou();
    void zoomMudou();
    void refeita();
    void escolhidasMudou();

private:
    struct Peca { quint8 tipo; float x, w, h; double y; int id; int rot; };   // tipo 0 = foto, 1 = título do dia
    void refazer(bool lista);
    void montar();
    void pintar(int id);
    static QPair<QString, QString> rotulo(const QDate &d);
    Biblioteca *m_b;
    QString m_vista = QStringLiteral("biblioteca"), m_busca, m_modo = QStringLiteral("dias");
    qreal m_largura = 0, m_altura = 0, m_zoom = 1;
    std::vector<int> m_ids;
    QHash<int, int> m_onde, m_peca;       // id → posição na lista; id → peça
    std::vector<Peca> m_pecas;
    std::vector<QPair<QString, QString>> m_rotulos;
    std::vector<std::pair<QDate, double>> m_dias;     // começo de cada dia no mosaico
    QVariantList m_marcas;
    QSet<int> m_sel;
    QList<int> m_ordem;
    int m_ultima = -1;
    int m_de = 0, m_ate = 0;
    double m_vde = 0, m_vate = 0, m_maior = 300;
};
