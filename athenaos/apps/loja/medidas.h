#pragma once
// Quanto cada app usa de memória (MB) aberto e parado, medido na própria Athena (iso/roteiro-e-medir-apps.py). 0 = ainda não medido.
#include <QHash>
#include <QString>
inline int memoriaMedida(const QString &id)
{
    static const QHash<QString, int> M{
#include "medidas.inc"
    };
    return M.value(id);
}
