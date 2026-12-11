#pragma once
// Ícone de um programa do Windows (.exe/.dll): lido dos recursos do próprio arquivo (formato PE), sem programa
// de fora. Pega o primeiro grupo de ícones (o que o Windows mostra) e, dele, a imagem maior.
#include <QByteArray>
#include <QFile>
#include <QImage>
#include <QtEndian>
#include <algorithm>
#include <cstring>

namespace IconeExe {

struct Leitor {
    const uchar *d = nullptr;
    qint64 n = 0;
    bool ok(qint64 pos, qint64 len) const { return pos >= 0 && len >= 0 && pos + len <= n; }
    quint16 u16(qint64 p) const { return ok(p, 2) ? qFromLittleEndian<quint16>(d + p) : 0; }
    quint32 u32(qint64 p) const { return ok(p, 4) ? qFromLittleEndian<quint32>(d + p) : 0; }
};

inline QImage ler(const QString &caminho, int lado)
{
    QFile f(caminho);
    if (!f.open(QIODevice::ReadOnly) || f.size() < 512) return {};
    uchar *mapa = f.map(0, f.size());
    if (!mapa) return {};
    Leitor L{mapa, f.size()};
    QImage resultado;
    do {
        if (L.u16(0) != 0x5A4D) break;                                   // "MZ"
        const qint64 pe = L.u32(0x3C);
        if (L.u32(pe) != 0x00004550) break;                              // "PE\0\0"
        const int nSecoes = L.u16(pe + 6);
        const int tamOpc = L.u16(pe + 20);
        const qint64 opc = pe + 24;
        const quint16 magia = L.u16(opc);
        const qint64 dirs = opc + (magia == 0x20B ? 112 : 96);
        const quint32 rvaRec = L.u32(dirs + 2 * 8);
        if (!rvaRec) break;
        const qint64 secoes = opc + tamOpc;
        auto arquivo = [&](quint32 rva) -> qint64 {                      // endereço virtual → posição no arquivo
            for (int i = 0; i < nSecoes && i < 96; ++i) {
                const qint64 s = secoes + i * 40;
                const quint32 va = L.u32(s + 12), vtam = qMax(L.u32(s + 8), L.u32(s + 16)), cru = L.u32(s + 20);
                if (rva >= va && rva < va + vtam) return qint64(cru) + (rva - va);
            }
            return -1;
        };
        const qint64 raiz = arquivo(rvaRec);
        if (raiz < 0) break;
        // entradas de um diretório de recursos: (id, deslocamento, é subdiretório)
        struct Entrada { quint32 id; quint32 desl; bool dir; };
        auto entradas = [&](qint64 diretorio) {
            QList<Entrada> l;
            const int total = L.u16(diretorio + 12) + L.u16(diretorio + 14);
            for (int i = 0; i < total && i < 4096; ++i) {
                const qint64 e = diretorio + 16 + i * 8;
                const quint32 nome = L.u32(e), alvo = L.u32(e + 4);
                l.append({nome, alvo & 0x7FFFFFFF, bool(alvo & 0x80000000)});
            }
            return l;
        };
        // primeira folha (dados) abaixo de um subdiretório: idioma qualquer
        auto dados = [&](quint32 desl, bool dir, qint64 *pos, quint32 *tam) {
            for (int nivel = 0; dir && nivel < 3; ++nivel) {
                const auto l = entradas(raiz + desl);
                if (l.isEmpty()) return false;
                desl = l.first().desl; dir = l.first().dir;
            }
            if (dir) return false;
            const qint64 e = raiz + desl;
            *pos = arquivo(L.u32(e)); *tam = L.u32(e + 4);
            return *pos >= 0 && L.ok(*pos, *tam);
        };
        QList<Entrada> icones, grupos;
        for (const Entrada &t : entradas(raiz)) {
            if (!t.dir) continue;
            if (t.id == 3) icones = entradas(raiz + t.desl);              // RT_ICON
            if (t.id == 14) grupos = entradas(raiz + t.desl);             // RT_GROUP_ICON
        }
        if (grupos.isEmpty() || icones.isEmpty()) break;
        qint64 gpos; quint32 gtam;
        if (!dados(grupos.first().desl, grupos.first().dir, &gpos, &gtam) || gtam < 6) break;
        const int qtd = L.u16(gpos + 4);
        // a melhor imagem: a maior (0 = 256 px), e com mais cores no empate
        int melhor = -1, melhorLado = 0, melhorBits = 0;
        for (int i = 0; i < qtd && 6 + (i + 1) * 14 <= int(gtam); ++i) {
            const qint64 e = gpos + 6 + i * 14;
            const int w = L.d[e] ? L.d[e] : 256, bits = L.u16(e + 6);
            if (w > melhorLado || (w == melhorLado && bits > melhorBits)) { melhor = i; melhorLado = w; melhorBits = bits; }
        }
        if (melhor < 0) break;
        const qint64 e = gpos + 6 + melhor * 14;
        const quint16 id = L.u16(e + 12);
        qint64 ipos = -1; quint32 itam = 0;
        for (const Entrada &ic : icones)
            if (ic.id == id) { dados(ic.desl, ic.dir, &ipos, &itam); break; }
        if (ipos < 0 || itam < 8) break;
        const QByteArray img(reinterpret_cast<const char *>(L.d + ipos), int(itam));
        if (img.startsWith("\x89PNG")) {
            resultado.loadFromData(img, "PNG");
        } else {
            // vira um .ico de uma imagem só (cabeçalho de 6 bytes + 1 entrada de 16)
            QByteArray ico(22, '\0');
            uchar *h = reinterpret_cast<uchar *>(ico.data());
            qToLittleEndian<quint16>(1, h + 2);
            qToLittleEndian<quint16>(1, h + 4);
            std::memcpy(h + 6, L.d + e, 8);                              // largura, altura, cores, reservado, planos, bits
            qToLittleEndian<quint32>(itam, h + 14);
            qToLittleEndian<quint32>(22, h + 18);
            ico.append(img);
            resultado.loadFromData(ico, "ICO");
        }
    } while (false);
    f.unmap(mapa);
    if (!resultado.isNull() && lado > 0 && (resultado.width() != lado || resultado.height() != lado))
        resultado = resultado.scaled(lado, lado, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return resultado;
}

} // namespace IconeExe
