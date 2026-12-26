// Mandar arquivos por e-mail com o app que a pessoa usa. Sem nenhum instalado, diz isso (antes o clique não fazia nada).
#pragma once
#include <QProcess>
#include <QStringList>

namespace Email {
inline bool temApp()
{
    QProcess p; p.start(QStringLiteral("xdg-mime"), {QStringLiteral("query"), QStringLiteral("default"), QStringLiteral("x-scheme-handler/mailto")});
    return p.waitForFinished(3000) && !p.readAllStandardOutput().trimmed().isEmpty();
}
// devolve o que dizer à pessoa quando não dá (vazio: o app de e-mail está abrindo)
inline QString enviar(const QStringList &caminhos)
{
    QStringList a; for (const QString &c : caminhos) a << QStringLiteral("--attach") << c;
    if (a.isEmpty()) return QStringLiteral("Só dá para mandar por e-mail o que está neste computador");
    if (!temApp()) return QStringLiteral("Nenhum app de e-mail instalado. Na Loja tem alguns, como o Thunderbird");
    return QProcess::startDetached(QStringLiteral("xdg-email"), a) ? QString() : QStringLiteral("Não consegui abrir o app de e-mail");
}
}
