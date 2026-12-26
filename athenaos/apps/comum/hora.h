#pragma once
// Relógio de 24 horas ou não (Configurações › Idioma, formatos e fuso). Todo app da Athena escreve a hora por aqui.
#include <KConfigGroup>
#include <KSharedConfig>
#include <QDateTime>
#include <QElapsedTimer>
#include <QString>

namespace Hora
{
// relê o arquivo no máximo a cada 3 segundos: a mudança chega sozinha nos apps abertos sem custar nada nas listas longas
inline bool ler(const char *chave, bool padrao)
{
    static thread_local QElapsedTimer t; static thread_local KSharedConfig::Ptr c;
    if (!c) { c = KSharedConfig::openConfig(QStringLiteral("athenarc")); t.start(); }
    else if (t.elapsed() > 3000) { c->reparseConfiguration(); t.restart(); }
    return c->group(QStringLiteral("Formatos")).readEntry(chave, padrao);
}
inline bool vinteQuatro() { return ler("Relogio24", true); }
inline bool semanaSegunda() { return ler("SemanaSegunda", false); }
inline QString formato() { return vinteQuatro() ? QStringLiteral("HH:mm") : QStringLiteral("h:mm AP"); }
inline QString texto(const QTime &t) { return t.toString(formato()); }
inline QString texto(const QDateTime &d) { return d.time().toString(formato()); }
}
