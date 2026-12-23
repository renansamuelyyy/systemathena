#pragma once
// A receita da edição e a conta que transforma a foto. É a mesma conta na prévia e na hora de salvar: o que aparece
// na tela é o que fica no arquivo.
#include <QImage>
#include <QJsonObject>
#include <QList>
#include <QPointF>
#include <QRectF>
#include <QString>

struct Receita {
    double expo = 0, cont = 0, sat = 0, temp = 0;      // -100 a 100
    int filtro = 0;                                    // 0 nenhum, 1 vivo, 2 quente, 3 filme, 4 preto e branco
    int giro = 0;                                      // quartos de volta
    bool espelho = false;
    double nivel = 0;                                  // graus, -45 a 45
    QRectF corte{0, 0, 1, 1};                          // parte da foto já virada
    struct Retoque { QList<QPointF> pontos; double raio = .02; QPointF de; };   // de 0 a 1 (raio e y pela largura/altura)
    QList<Retoque> retoques;
    struct Texto { QString t; double x = .5, y = .5, tam = .08; QString cor = QStringLiteral("#FFFFFF"); int fonte = 0; bool faixa = false; };
    QList<Texto> textos;

    bool neutra() const { return expo == 0 && cont == 0 && sat == 0 && temp == 0 && filtro == 0 && giro == 0 && !espelho && nivel == 0 && corte == QRectF(0, 0, 1, 1) && retoques.isEmpty() && textos.isEmpty(); }
    QJsonObject json() const;
    static Receita ler(const QJsonObject &o);
};

// tamanho da foto depois de virada (sem o corte)
QSizeF tamanhoVirado(const QSize &base, const Receita &r);
// partes da conta, nesta ordem
void retocar(QImage &img, const Receita::Retoque &q);                    // apaga a mancha usando um pedaço parecido
QPointF acharPedaco(const QImage &img, const Receita::Retoque &q);       // de onde copiar (guardado na receita)
QImage virarECortar(const QImage &img, const Receita &r, bool cortar);
void colorir(QImage &img, const Receita &r);
QRectF caixaDoTexto(const Receita::Texto &t, const QSizeF &tela);
void escrever(QImage &img, const QList<Receita::Texto> &textos);
QImage aplicar(QImage base, const Receita &r);                           // tudo junto (para salvar)
// ajuste automático: exposição, contraste, saturação e temperatura
void melhorar(const QImage &img, Receita &r);
