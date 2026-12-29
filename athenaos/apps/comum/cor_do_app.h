#pragma once
// Cor do quadradinho com a inicial, para apps, sites e apps do celular que não têm ícone no computador (Mensagens, barra e widgets)
#include <QHash>
#include <QString>
#include <QStringList>

inline QString corDoApp(const QString &nome)
{
    static const QHash<QString, QString> marcas = {
        {QStringLiteral("instagram"), QStringLiteral("#D6336C")}, {QStringLiteral("whatsapp"), QStringLiteral("#25A55F")},
        {QStringLiteral("spotify"), QStringLiteral("#2FA84F")}, {QStringLiteral("telegram"), QStringLiteral("#2AABEE")},
        {QStringLiteral("youtube"), QStringLiteral("#FF0033")}, {QStringLiteral("gmail"), QStringLiteral("#EA4335")},
        {QStringLiteral("discord"), QStringLiteral("#5865F2")}, {QStringLiteral("x"), QStringLiteral("#1C1F26")},
        {QStringLiteral("facebook"), QStringLiteral("#1877F2")}, {QStringLiteral("messenger"), QStringLiteral("#0084FF")},
        {QStringLiteral("tiktok"), QStringLiteral("#1C1F26")}, {QStringLiteral("linkedin"), QStringLiteral("#0A66C2")},
        {QStringLiteral("netflix"), QStringLiteral("#E50914")}, {QStringLiteral("twitch"), QStringLiteral("#9146FF")},
        {QStringLiteral("reddit"), QStringLiteral("#FF4500")}, {QStringLiteral("github"), QStringLiteral("#24292F")},
        {QStringLiteral("outlook"), QStringLiteral("#0F6CBD")}, {QStringLiteral("teams"), QStringLiteral("#5B5FC7")},
        {QStringLiteral("mensagens"), QStringLiteral("#34C759")}, {QStringLiteral("telefone"), QStringLiteral("#34C759")}};
    const QString k = nome.toLower();
    for (auto it = marcas.cbegin(); it != marcas.cend(); ++it)
        if (k == it.key() || (it.key().size() > 2 && k.contains(it.key()))) return it.value();
    static const QStringList paleta = {QStringLiteral("#0A84FF"), QStringLiteral("#5E5CE6"), QStringLiteral("#FF9F0A"), QStringLiteral("#30B0C7"),
                                       QStringLiteral("#FF375F"), QStringLiteral("#34C759"), QStringLiteral("#AF52DE"), QStringLiteral("#FF6B35")};
    return paleta[int(qHash(k) % uint(paleta.size()))];
}

inline QString inicialDoApp(const QString &nome)
{
    for (const QChar c : nome)
        if (c.isLetterOrNumber()) return QString(c.toUpper());
    return QStringLiteral("?");
}
