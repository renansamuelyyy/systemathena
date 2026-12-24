#pragma once
// As contas já feitas, da Calculadora e da Busca, uma por linha em ~/.local/share/athena/contas.jsonl
// ({"c": "480 × 25%", "r": "120", "t": 1798000000, "v": 120}). A mais nova é a última linha; ficam as 200 últimas.
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QVariantList>

namespace ContasFeitas
{
inline QString arquivo() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/contas.jsonl"); }
inline QList<QByteArray> linhas()
{
    QFile f(arquivo()); if (!f.open(QIODevice::ReadOnly)) return {};
    QList<QByteArray> l;
    for (const QByteArray &x : f.readAll().split('\n')) if (!x.trimmed().isEmpty()) l << x;
    return l;
}
inline void gravar(const QList<QByteArray> &l)
{
    QDir().mkpath(QFileInfo(arquivo()).path());
    QSaveFile f(arquivo()); if (!f.open(QIODevice::WriteOnly)) return;
    for (const QByteArray &x : l) f.write(x + '\n');
    f.commit();
}
inline void guardar(const QString &conta, const QString &resultado, const QVariant &valor = {})
{
    QList<QByteArray> l = linhas();
    // a mesma conta duas vezes seguidas fica uma só
    if (!l.isEmpty()) { const auto o = QJsonDocument::fromJson(l.last()).object(); if (o.value(QLatin1String("c")).toString() == conta && o.value(QLatin1String("r")).toString() == resultado) return; }
    QJsonObject o{{QStringLiteral("c"), conta}, {QStringLiteral("r"), resultado}, {QStringLiteral("t"), QDateTime::currentSecsSinceEpoch()}};
    if (valor.isValid()) o[QStringLiteral("v")] = valor.toDouble();      // sem arredondar, para continuar a conta depois
    l << QJsonDocument(o).toJson(QJsonDocument::Compact);
    while (l.size() > 200) l.removeFirst();
    gravar(l);
}
// da mais nova para a mais antiga; "i" é a linha dela no arquivo
inline QVariantList ler()
{
    QVariantList r; const auto l = linhas();
    for (int i = int(l.size()) - 1; i >= 0; --i) {
        const auto o = QJsonDocument::fromJson(l[i]).object();
        if (!o.isEmpty()) r << QVariantMap{{QStringLiteral("conta"), o.value(QLatin1String("c")).toString()}, {QStringLiteral("resultado"), o.value(QLatin1String("r")).toString()}, {QStringLiteral("valor"), o.contains(QLatin1String("v")) ? QVariant(o.value(QLatin1String("v")).toDouble()) : QVariant()}, {QStringLiteral("i"), i}};
    }
    return r;
}
inline void apagar(int i) { auto l = linhas(); if (i >= 0 && i < l.size()) { l.removeAt(i); gravar(l); } }
inline void apagarTudo() { QFile::remove(arquivo()); }
}
