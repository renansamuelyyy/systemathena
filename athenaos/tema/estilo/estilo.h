#pragma once
#include <QProxyStyle>
#include <QStylePlugin>

// Estilo "Athena": os controles dos apps do KDE no desenho da Athena (o mesmo dos apps nativos): botões de
// 26 px com cantos de 7, campos de 30 px com cantos de 8 e anel de foco na cor de destaque, abas em segmentos,
// menus de cantos 12 com o item escolhido na cor de destaque, caixas de marcar e botões de opção de 16 px,
// controle deslizante com bolinha branca, barras de rolagem finas e dicas escuras.
// Por baixo é o Breeze (QProxyStyle): tudo o que não é desenhado aqui continua como no Breeze.
class Estilo : public QProxyStyle
{
    Q_OBJECT
public:
    Estilo();
    void drawPrimitive(PrimitiveElement e, const QStyleOption *o, QPainter *p, const QWidget *w = nullptr) const override;
    void drawControl(ControlElement e, const QStyleOption *o, QPainter *p, const QWidget *w = nullptr) const override;
    void drawComplexControl(ComplexControl c, const QStyleOptionComplex *o, QPainter *p, const QWidget *w = nullptr) const override;
    QRect subControlRect(ComplexControl c, const QStyleOptionComplex *o, SubControl sc, const QWidget *w = nullptr) const override;
    QRect subElementRect(SubElement e, const QStyleOption *o, const QWidget *w = nullptr) const override;
    QSize sizeFromContents(ContentsType t, const QStyleOption *o, const QSize &s, const QWidget *w = nullptr) const override;
    int pixelMetric(PixelMetric m, const QStyleOption *o = nullptr, const QWidget *w = nullptr) const override;
    int styleHint(StyleHint h, const QStyleOption *o = nullptr, const QWidget *w = nullptr, QStyleHintReturn *r = nullptr) const override;
    void polish(QWidget *w) override;
    bool eventFilter(QObject *o, QEvent *e) override;
    void unpolish(QWidget *w) override;
    using QProxyStyle::polish;
    using QProxyStyle::unpolish;
};

class EstiloPlugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "athena.json")
public:
    QStyle *create(const QString &chave) override;
};
