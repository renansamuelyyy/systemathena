#pragma once
#include "../comum/hora.h"
#include <QObject>
#include <QStringList>
#include <QVariant>

// Idioma dos apps de fora, formatos (data, dinheiro, medidas) e fuso. O idioma e os formatos ficam no plasma-localerc, que o
// sistema lê ao entrar; a semana e o relógio de 24 horas ficam no athenarc e valem na hora em toda a Athena.
class Formatos : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QStringList idiomas READ idiomas NOTIFY mudou)          // na ordem: o primeiro é o que vale ("pt_BR", "en_US")
    Q_PROPERTY(QString regiao READ regiao NOTIFY mudou)                // "pt_BR"
    Q_PROPERTY(QString hora READ hora NOTIFY mudou)                    // "HH:mm" ou "h:mm AP"
    Q_PROPERTY(bool faltaEntrar READ faltaEntrar NOTIFY mudou)         // mudou desde que a sessão começou
public:
    explicit Formatos(QObject *pai = nullptr);
    QStringList idiomas() const;
    QString regiao() const;
    QString hora() const { return Hora::formato(); }
    bool faltaEntrar() const;
    Q_INVOKABLE void definirIdiomas(const QStringList &l);
    Q_INVOKABLE void definirRegiao(const QString &r);
    Q_INVOKABLE QVariantList todosIdiomas() const;                     // [{codigo, nome}]
    Q_INVOKABLE QVariantList todasRegioes() const;                     // só as que o sistema tem
    Q_INVOKABLE QString nomeIdioma(const QString &codigo) const;
    Q_INVOKABLE QVariantMap exemplos(const QString &regiao, bool vinteQuatro) const;
    Q_INVOKABLE QVariantList cidades(const QString &busca, const QString &atual) const;   // [{cidade, lugar, zona}]
    Q_INVOKABLE QString horaEm(const QString &zona, bool vinteQuatro) const;
Q_SIGNALS:
    void mudou();
private:
    QString m_inicioIdioma, m_inicioRegiao;
    mutable QList<QStringList> m_cidades;
};
