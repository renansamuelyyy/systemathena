#pragma once
// Tamanho de arquivo, de disco e de download, igual no sistema inteiro: 1 GB = 1000³ (como na caixa do pendrive),
// uma casa até 100 e nenhuma depois. O irmão em QML é Formato.disco. (Memória do computador é outra conta: Formato.memoria.)
#include <QString>

namespace Tamanho
{
inline QString disco(double b)
{
    if (!(b >= 0)) return QStringLiteral("—");
    if (b < 1000) return QString::number(qRound(b)) + (qRound(b) == 1 ? QStringLiteral(" byte") : QStringLiteral(" bytes"));
    static const char *u[] = {" KB", " MB", " GB", " TB"}; int i = 0; b /= 1000; while (b >= 999.5 && i < 3) { b /= 1000; ++i; }
    QString t = QString::number(b, 'f', i == 0 || b >= 99.95 ? 0 : 1); if (t.endsWith(QLatin1String(".0"))) t.chop(2);
    return t.replace(QLatin1Char('.'), QLatin1Char(',')) + QLatin1String(u[i]);
}
}
