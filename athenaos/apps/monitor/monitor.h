#pragma once
// Monitor: junta os processos em apps, separa o que é da Athena, e fecha o que a pessoa pedir
#include "coletor.h"
#include <QAbstractListModel>
#include <QColor>
#include <QThread>
#include <QTimer>

// lista que muda de lugar sem piscar: cada linha é reconhecida pelo "id"
class Linhas : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int quantos READ quantos NOTIFY mudou)
public:
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : int(m_l.size()); } int quantos() const { return int(m_l.size()); }
    QVariant data(const QModelIndex &i, int r) const override { return r == Qt::UserRole && i.isValid() && i.row() < m_l.size() ? m_l[i.row()] : QVariant(); }
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole, "d"}}; }
    void por(const QList<QVariantMap> &n); Q_INVOKABLE QVariantMap em(int i) const { return m_l.value(i); } Q_INVOKABLE int onde(const QString &id) const { for (int i = 0; i < m_l.size(); ++i) if (m_l[i].value(QStringLiteral("id")).toString() == id) return i; return -1; }
Q_SIGNALS:
    void mudou();
private:
    QList<QVariantMap> m_l;
};

class Monitor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ativo READ ativo WRITE setAtivo NOTIFY ativoMudou)
    Q_PROPERTY(QString ordem READ ordem WRITE setOrdem NOTIFY ordemMudou)             // mem, cpu, nome
    Q_PROPERTY(QString busca READ busca WRITE setBusca NOTIFY ordemMudou)
    Q_PROPERTY(QVariantList janelas READ janelas WRITE setJanelas NOTIFY janelasMudaram)  // [{pid, app, nome, minimizada, linha}] do KWin
    Q_PROPERTY(Linhas *apps READ apps CONSTANT)
    Q_PROPERTY(Linhas *tudo READ tudo CONSTANT)
    Q_PROPERTY(double total READ total NOTIFY mediu)
    Q_PROPERTY(double usada READ usada NOTIFY mediu)
    Q_PROPERTY(double troca READ troca NOTIFY mediu)
    Q_PROPERTY(double cpu READ cpu NOTIFY mediu)
    Q_PROPERTY(QVariantList partes READ partes NOTIFY mediu)                          // a barra: [{nome, cor, mem}]
    Q_PROPERTY(QVariantList aoLigar READ aoLigar NOTIFY aoLigarMudou)
public:
    explicit Monitor(QObject *pai = nullptr); ~Monitor() override;
    bool ativo() const { return m_t.isActive(); } void setAtivo(bool a); QString ordem() const { return m_ordem; } void setOrdem(const QString &o) { if (o == m_ordem) return; m_ordem = o; montar(); Q_EMIT ordemMudou(); } QString busca() const { return m_busca; } void setBusca(const QString &b) { if (b == m_busca) return; m_busca = b; montar(); Q_EMIT ordemMudou(); }
    QVariantList janelas() const { return m_jan; } void setJanelas(const QVariantList &j) { m_jan = j; Q_EMIT janelasMudaram(); if (!m_espera.isActive()) m_espera.start(); } Linhas *apps() { return &m_apps; } Linhas *tudo() { return &m_tudo; }
    double total() const { return double(m_r.total); } double usada() const { return double(m_r.usada); } double troca() const { return double(m_r.troca); } double cpu() const { return m_r.cpu; } QVariantList partes() const { return m_partes; } QVariantList aoLigar() const;
    Q_INVOKABLE QVariantMap detalhes(const QString &id) const;                         // de um app ou de um processo ("p123")
    Q_INVOKABLE void terminar(const QString &id, bool forca = false); Q_INVOKABLE bool vivo(const QString &id) const; Q_INVOKABLE void abrirGrafico() const;
    Q_INVOKABLE void ligarCom(const QString &id, bool sim); Q_INVOKABLE void porAoLigar(const QString &app); Q_INVOKABLE void tirarAoLigar(const QString &id); Q_INVOKABLE QVariantList instalados(const QString &busca) const;
Q_SIGNALS:
    void ativoMudou(); void ordemMudou(); void janelasMudaram(); void mediu(); void aoLigarMudou(); void aviso(const QString &t); void pedir();
private:
    struct Grupo { QString id, nome, icone; int janelas = 0, minimizadas = 0; double cpu = 0; qint64 mem = 0; QList<int> pids; bool toca = false; };
    void montar(); QColor cor(const QString &icone); QString legenda(const Grupo &g) const; static QPair<QString, QString> apelido(const Proc &p);
    QThread m_fio; Coletor *m_c; QTimer m_t, m_espera; Retrato m_r; bool m_medindo = false; QString m_ordem = QStringLiteral("mem"), m_busca; QVariantList m_jan, m_partes; Linhas m_apps, m_tudo; QHash<QString, Grupo> m_g; QHash<int, QString> m_doApp; QHash<QString, QColor> m_cores; QHash<QString, QString> m_nomeApp;
};
