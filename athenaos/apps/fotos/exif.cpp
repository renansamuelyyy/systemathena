#include "exif.h"
#include <QDateTime>
#include <QFile>
#include <cstring>

namespace {
struct Tiff {
    const uchar *p; qsizetype n; bool le;
    bool cabe(quint32 o, quint32 t) const { return qint64(o) + t <= n; }
    quint16 u16(quint32 o) const { return !cabe(o, 2) ? 0 : le ? p[o] | p[o + 1] << 8 : p[o] << 8 | p[o + 1]; }
    quint32 u32(quint32 o) const { return !cabe(o, 4) ? 0 : le ? p[o] | p[o + 1] << 8 | p[o + 2] << 16 | quint32(p[o + 3]) << 24
                                                              : quint32(p[o]) << 24 | p[o + 1] << 16 | p[o + 2] << 8 | p[o + 3]; }
    double racional(quint32 o) const { const quint32 d = u32(o + 4); return d ? double(u32(o)) / d : 0; }
    QString texto(quint32 e) const   // entrada (12 bytes) do tipo ASCII
    {
        const quint32 q = u32(e + 4), o = q > 4 ? u32(e + 8) : e + 8;
        if (!q || q > 4096 || !cabe(o, q)) return {};
        QByteArray b(reinterpret_cast<const char *>(p + o), q);
        const int z = b.indexOf('\0');
        return QString::fromUtf8(z >= 0 ? b.left(z) : b).trimmed();
    }
    template<class F> void cada(quint32 ifd, F f) const
    {
        const int q = u16(ifd);
        if (!ifd || q > 512) return;
        for (int i = 0; i < q; ++i) { const quint32 e = ifd + 2 + i * 12; if (!cabe(e, 12)) return; f(u16(e), e); }
    }
};

// onde o EXIF começa (cabeçalho TIFF) dentro do que foi lido; -1 = não tem
qsizetype acharTiff(const QByteArray &b)
{
    const auto tiff = [&](qsizetype i) { return i >= 0 && i + 8 < b.size() && (!memcmp(b.constData() + i, "II*\0", 4) || !memcmp(b.constData() + i, "MM\0*", 4)); };
    if (tiff(0)) return 0;                                                    // TIFF e a maioria dos RAW
    if (b.size() > 4 && uchar(b[0]) == 0xFF && uchar(b[1]) == 0xD8) {        // JPEG: anda pelos blocos
        qsizetype i = 2;
        while (i + 10 < b.size() && uchar(b[i]) == 0xFF) {
            const uchar m = b[i + 1];
            if (m == 0xDA) break;
            const int t = uchar(b[i + 2]) << 8 | uchar(b[i + 3]);
            if (m == 0xE1 && !memcmp(b.constData() + i + 4, "Exif\0\0", 6) && tiff(i + 10)) return i + 10;
            i += 2 + t;
        }
        return -1;
    }
    if (b.startsWith("Exif")) { for (qsizetype i = 4; i < 40; ++i) if (tiff(i)) return i; return -1; }
    for (const auto &marca : {QByteArray("eXIf"), QByteArray("Exif\0\0", 6), QByteArray("EXIF")}) {
        for (qsizetype i = b.indexOf(marca); i >= 0; i = b.indexOf(marca, i + 1)) {
            for (int pulo : {4, 6, 8, 14}) if (tiff(i + pulo)) return i + pulo;
        }
    }
    return -1;
}

// posição do EXIF num HEIC/AVIF: caixa "meta" → "iinf" (qual item é o Exif) → "iloc" (onde ele fica)
qint64 exifNoHeif(const QByteArray &b)
{
    const auto n = [&](qsizetype o, int t) { quint64 v = 0; for (int i = 0; i < t; ++i) v = v << 8 | (o + i < b.size() ? uchar(b[o + i]) : 0); return v; };
    const auto caixa = [&](qsizetype de, qsizetype ate, const char *nome) -> std::pair<qsizetype, qsizetype> {
        while (de + 8 <= ate && de + 8 <= b.size()) {
            const quint64 t = n(de, 4);
            if (!memcmp(b.constData() + de + 4, nome, 4)) return {de + 8, de + qsizetype(t)};
            if (t < 8) break;
            de += t;
        }
        return {-1, -1};
    };
    const auto meta = caixa(0, b.size(), "meta");
    if (meta.first < 0) return 0;
    const auto inf = caixa(meta.first + 4, meta.second, "iinf"), loc = caixa(meta.first + 4, meta.second, "iloc");
    if (inf.first < 0 || loc.first < 0) return 0;
    const int vi = int(n(inf.first, 1));
    qsizetype o = inf.first + 4 + (vi ? 4 : 2);
    qint64 item = -1;
    while (o + 16 < inf.second && o + 20 < b.size()) {
        const quint64 t = n(o, 4);
        if (t < 8) break;
        const int v = int(n(o + 8, 1)), larg = v >= 3 ? 4 : 2;
        if (v >= 2 && !memcmp(b.constData() + o + 12 + larg + 2, "Exif", 4)) { item = qint64(n(o + 12, larg)); break; }
        o += t;
    }
    if (item < 0) return 0;
    const int v = int(n(loc.first, 1));
    o = loc.first + 4;
    const int so = int(n(o, 1)) >> 4, sl = int(n(o, 1)) & 15, sb = int(n(o + 1, 1)) >> 4, si = v ? int(n(o + 1, 1)) & 15 : 0;
    const quint64 q = n(o + 2, v < 2 ? 2 : 4);
    o += v < 2 ? 4 : 6;
    for (quint64 i = 0; i < q && o < loc.second; ++i) {
        const qint64 id = qint64(n(o, v < 2 ? 2 : 4));
        o += v < 2 ? 2 : 4;
        int metodo = 0;
        if (v) { metodo = int(n(o, 2)) & 15; o += 2; }
        o += 2;
        const quint64 base = n(o, sb);
        o += sb;
        const int e = int(n(o, 2));
        o += 2;
        if (id == item && e > 0 && metodo == 0) return qint64(base + n(o + si, so));
        o += qsizetype(e) * (si + so + sl);
    }
    return 0;
}

QByteArray comeco(const QString &caminho)
{
    QFile f(caminho);
    if (!f.open(QIODevice::ReadOnly)) return {};
    QByteArray b = f.read(256 * 1024);
    if (b.mid(4, 4) == "ftyp") {                    // HEIC e AVIF: o índice do arquivo diz onde o EXIF está
        const qint64 o = exifNoHeif(b);
        if (o > 0 && f.seek(o)) return f.read(128 * 1024).prepend("Exif");
        return {};
    }
    if (b.startsWith("RIFF") && f.size() > b.size()) { f.seek(qMax<qint64>(0, f.size() - 128 * 1024)); b = f.readAll(); }   // WebP: no fim do arquivo
    return b;
}
}

Exif lerExif(const QString &caminho)
{
    Exif x;
    const QByteArray b = comeco(caminho);
    const qsizetype i = acharTiff(b);
    if (i < 0) return x;
    const Tiff t{reinterpret_cast<const uchar *>(b.constData()) + i, b.size() - i, b[i] == 'I'};
    QString marca, modelo, quando, quando2;
    quint32 sub = 0, gps = 0;
    t.cada(t.u32(4), [&](quint16 tag, quint32 e) {
        if (tag == 0x010F) marca = t.texto(e);
        else if (tag == 0x0110) modelo = t.texto(e);
        else if (tag == 0x0132) quando2 = t.texto(e);
        else if (tag == 0x8769) sub = t.u32(e + 8);
        else if (tag == 0x8825) gps = t.u32(e + 8);
    });
    if (sub) t.cada(sub, [&](quint16 tag, quint32 e) {
        if (tag == 0x9003) quando = t.texto(e);
        else if (t.u16(e + 2) != 5 && tag != 0x8827) return;      // os três abaixo são sempre frações
        else if (tag == 0x829A) x.exposicao = t.racional(t.u32(e + 8));
        else if (tag == 0x829D) x.abertura = t.racional(t.u32(e + 8));
        else if (tag == 0x8827) x.iso = t.u16(e + 8);
        else if (tag == 0x920A) x.foco = t.racional(t.u32(e + 8));
    });
    if (gps) {
        QString ns, eo; double la = 0, lo = 0; int achou = 0;
        const auto graus = [&](quint32 e) { const quint32 o = t.u32(e + 8); return t.racional(o) + t.racional(o + 8) / 60 + t.racional(o + 16) / 3600; };
        t.cada(gps, [&](quint16 tag, quint32 e) {
            if (tag == 1) ns = t.texto(e); else if (tag == 2 && t.u16(e + 2) == 5) { la = graus(e); ++achou; }
            else if (tag == 3) eo = t.texto(e); else if (tag == 4 && t.u16(e + 2) == 5) { lo = graus(e); ++achou; }
        });
        if (achou == 2 && (la != 0 || lo != 0) && la <= 90 && lo <= 180) { x.local = true; x.lat = ns.startsWith(QLatin1Char('S')) ? -la : la; x.lon = eo.startsWith(QLatin1Char('W')) ? -lo : lo; }
    }
    if (quando.isEmpty()) quando = quando2;
    const QDateTime d = QDateTime::fromString(quando.left(19), QStringLiteral("yyyy:MM:dd HH:mm:ss"));
    if (d.isValid() && d.date().year() > 1900) x.data = d.toMSecsSinceEpoch();
    x.camera = modelo.startsWith(marca, Qt::CaseInsensitive) || marca.isEmpty() ? modelo : (marca + QLatin1Char(' ') + modelo).trimmed();
    return x;
}

bool copiarExif(const QString &origem, const QString &destino)
{
    QFile o(origem), d(destino);
    if (!o.open(QIODevice::ReadOnly)) return false;
    const QByteArray b = o.read(256 * 1024);
    const qsizetype i = acharTiff(b);
    if (i < 10 || uchar(b[0]) != 0xFF || uchar(b[1]) != 0xD8) return false;
    const qsizetype ini = i - 10;
    const int tam = 2 + (uchar(b[ini + 2]) << 8 | uchar(b[ini + 3]));
    if (ini + tam > b.size()) return false;
    QByteArray bloco = b.mid(ini, tam);
    const Tiff t{reinterpret_cast<const uchar *>(bloco.constData()) + 10, bloco.size() - 10, bloco[10] == 'I'};
    quint32 onde = 0;
    t.cada(t.u32(4), [&](quint16 tag, quint32 e) { if (tag == 0x0112) onde = e + 8; });
    if (onde) { bloco[10 + onde + (t.le ? 0 : 1)] = 1; bloco[10 + onde + (t.le ? 1 : 0)] = 0; }
    if (!d.open(QIODevice::ReadWrite)) return false;
    QByteArray n = d.readAll();
    if (n.size() < 4 || uchar(n[0]) != 0xFF) return false;
    qsizetype pos = 2;
    if (uchar(n[3]) == 0xE0) pos += 2 + (uchar(n[4]) << 8 | uchar(n[5]));   // depois do JFIF
    n.insert(pos, bloco);
    d.seek(0);
    return d.write(n) == n.size() && d.resize(n.size());
}
