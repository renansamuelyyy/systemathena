#pragma once
// O catálogo da Loja (o arquivo do athena-loja-indice), só leitura: páginas, busca e a ficha de cada app.
#include <QObject>
#include <QSqlDatabase>
#include <QVariantList>

class Catalogo : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool pronto READ pronto NOTIFY mudou)
    Q_PROPERTY(int versao READ versao NOTIFY mudou)
    Q_PROPERTY(int total READ total NOTIFY mudou)
public:
    explicit Catalogo(QObject *pai = nullptr);
    bool pronto() const { return m_pronto; } int versao() const { return m_versao; } int total() const { return m_total; }
    void abrir();                                       // abre o mais novo: o que veio no sistema ou o feito depois
    static QString doSistema(); static QString daPessoa();
    QString edicaoDoFlathub() const { return m_flathub; }

    Q_INVOKABLE QVariantMap ficha(const QString &id) const;           // tudo
    Q_INVOKABLE QVariantMap linha(const QString &id) const;           // o que uma linha da lista mostra
    Q_INVOKABLE QVariantList porIds(const QStringList &ids) const;
    Q_INVOKABLE QVariantList lista(const QString &secao, const QString &sub, const QString &ordem = QString(), int limite = 2000) const;
    Q_INVOKABLE QVariantList partes(const QString &secao) const;      // os filtros de uma página, os mais procurados primeiro
    Q_INVOKABLE QVariantList procurar(const QString &texto, int limite = 60) const;
    Q_INVOKABLE QVariantList queAbrem(const QString &tipo) const;
    Q_INVOKABLE QVariantMap parecidoCom(const QString &texto) const;  // "photoshop" → {nome: Photoshop}: só existe para Windows
    QString idDoDesktop(const QString &desktop) const;
Q_SIGNALS:
    void mudou();
private:
    QVariantMap linhaDe(const class QSqlQuery &q) const; QString icone(const QString &nome, bool debian) const;
    QSqlDatabase m_db; bool m_pronto = false; int m_versao = 0, m_total = 0; QString m_flathub;
};
