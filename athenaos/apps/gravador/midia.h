#pragma once
// O som do Gravador (tocar, gravar, desenhar a onda) usa o Qt Multimedia, que é pesado de carregar. Ele fica
// numa biblioteca à parte (libathena-gravador-midia), carregada só depois que a janela já apareceu: o app
// abre na hora e o som chega um instante depois. Esta é a conversa entre os dois (sem tipos do Qt Multimedia).
//
// Sinais do objeto() (ligados pelo nome): reproducaoMudou(), microfoneMudou(), nivel(float),
// gravacaoTerminou(QString), analisado(QString,double,QList<float>), erro(QString)
#include <QString>
class QObject;

class MidiaGravador
{
public:
    virtual ~MidiaGravador() = default;
    virtual QObject *objeto() = 0;
    virtual bool temMicrofone() const = 0;
    virtual void setFonte(const QString &caminho) = 0;
    virtual void tocarOuPausar() = 0;
    virtual void parar() = 0;
    virtual bool tocando() const = 0;
    virtual double posicao() const = 0;
    virtual double duracao() const = 0;
    virtual double velocidade() const = 0;
    virtual void setVelocidade(double v) = 0;
    virtual void buscar(double ms) = 0;
    virtual QString extensao() const = 0;          // ".ogg", ".m4a" ou ".wav", o que o sistema souber gravar
    virtual bool gravar(const QString &caminho) = 0;
    virtual void pararGravacao() = 0;
    virtual void analisar(const QString &caminho) = 0;
};

#define ATHENA_GRAVADOR_MIDIA "athena_gravador_midia"
using CriarMidiaGravador = MidiaGravador *(*)(QObject *pai);
