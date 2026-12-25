#include "capas.h"
#include "acervo.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QMutex>
#include <QPainter>
#include <QPainterPath>
#include <QStandardPaths>
#include <QUrl>
#include <taglib/fileref.h>
#include <taglib/tpropertymap.h>
#include <taglib/tvariant.h>
#include <cmath>

Acervo *Capas::acervo = nullptr;
static QString q(const char *t) { return QString::fromUtf8(t); }
static QString pasta() { static const QString p = [] { const QString x = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + q("/athena/capas"); QDir().mkpath(x); return x; }(); return p; }
static QImage quadrada(QImage i, int lado) { const int m = qMin(i.width(), i.height()); if (m <= 0) return {}; i = i.copy((i.width() - m) / 2, (i.height() - m) / 2, m, m); return m > lado ? i.scaled(lado, lado, Qt::IgnoreAspectRatio, Qt::SmoothTransformation) : i; }

QImage Capas::procurar(const QString &c)
{
    if (c.isEmpty()) return {};
    {
        const TagLib::FileRef r(QFile::encodeName(c).constData(), false);
        if (!r.isNull()) { QImage melhor; for (const auto &p : r.complexProperties("PICTURE")) if (p.contains("data")) { const auto d = p["data"].value<TagLib::ByteVector>(); QImage i = QImage::fromData(reinterpret_cast<const uchar *>(d.data()), int(d.size())); const bool frente = p.contains("pictureType") && p["pictureType"].value<TagLib::String>() == "Front Cover"; if (!i.isNull() && (melhor.isNull() || frente)) { melhor = i; if (frente) break; } } if (!melhor.isNull()) return melhor; }
    }
    // a imagem que veio na pasta do álbum
    const QDir d = QFileInfo(c).dir(); QString esta; int nota = 0;
    for (const QFileInfo &f : d.entryInfoList({q("*.jpg"), q("*.jpeg"), q("*.png"), q("*.webp")}, QDir::Files)) { const QString n = f.completeBaseName().toLower(); const int k = n == q("cover") || n == q("capa") ? 5 : n == q("folder") || n == q("front") ? 4 : n.contains(q("cover")) || n.contains(q("front")) || n.contains(q("capa")) ? 3 : n.startsWith(q("albumart")) ? 2 : 0; if (k > nota) { nota = k; esta = f.absoluteFilePath(); } }
    if (esta.isEmpty()) return {}; QImageReader r(esta); r.setAutoTransform(true); return r.read();
}
QImage Capas::inventar(const QString &capa)
{
    const QByteArray h = QCryptographicHash::hash(capa.toUtf8(), QCryptographicHash::Sha1); const auto b = [&](int i) { return uint(uchar(h[i])); };
    static const char *tons[][5] = {{"#16324F", "#2A628F", "#7FB7D6", "#FFB45A", "#F6E7CB"}, {"#C4472D", "#8E2F1D", "#F3A65A", "#FCE9CF", "#2B1A17"}, {"#1F6B4A", "#134232", "#8FCB9B", "#F4C84A", "#F7F1DE"}, {"#26194D", "#4B3390", "#A78BDA", "#F6E3A8", "#F3EEFF"}, {"#F1C84B", "#D99A1E", "#FFF3CF", "#1E5B43", "#3A2A12"},
                                    {"#5B7C8D", "#39525F", "#A9C4CE", "#F2F6F7", "#E39A5C"}, {"#D9577A", "#97304F", "#F6B7C4", "#FFE9DC", "#3B1526"}, {"#1D2026", "#3A3F4B", "#E7A23B", "#F1E3C8", "#7A8194"}, {"#0E7C86", "#07525A", "#7ED0CB", "#FFD27A", "#EAF7F5"}, {"#EFE3D0", "#D8BE9C", "#B4532E", "#2D6F92", "#4A3222"}};
    const auto &t = tons[b(0) % 10]; const auto c = [&](int i) { return QColor(QLatin1String(t[i])); };
    QImage im(640, 640, QImage::Format_RGB32); im.fill(c(0)); QPainter p(&im); p.setRenderHint(QPainter::Antialiasing); p.scale(3.2, 3.2); p.setPen(Qt::NoPen); const double v = b(2) / 255., w = b(3) / 255.;
    const auto onda = [&](double y, double alt, double fase, const QColor &k) { QPainterPath o(QPointF(0, 200)); for (int x = 0; x <= 200; x += 2) o.lineTo(x, y + alt * std::sin(x / 200. * 2 * M_PI * 1.5 + fase)); o.lineTo(200, 200); o.closeSubpath(); p.fillPath(o, k); };
    switch (b(1) % 8) {
    case 0: p.setBrush(c(3)); p.drawEllipse(QPointF(60 + 90 * v, 62), 28, 28); onda(122, 9, w * 6, c(1)); onda(150, 9, w * 6 + 1.4, c(2)); break;                                           // sol e ondas
    case 1: { QPainterPath l; l.addEllipse(QPointF(98 + 14 * v, 96), 52, 52); QPainterPath s; s.addEllipse(QPointF(124 + 14 * v, 76), 47, 47); p.fillPath(l.subtracted(s), c(3)); p.setBrush(c(4)); for (int i = 0; i < 7; ++i) p.drawEllipse(QPointF(18 + (b(4 + i) % 165), 14 + (b(11 + i) % 172)), 2.4, 2.4); break; }      // lua
    case 2: { p.setBrush(c(3)); p.drawEllipse(QPointF(140 - 70 * v, 66), 22, 22); const auto monte = [&](double x, double y, double l, const QColor &k) { QPainterPath m(QPointF(x - l, 200)); m.lineTo(x, y); m.lineTo(x + l, 200); m.closeSubpath(); p.fillPath(m, k); }; monte(60 + 20 * w, 78, 100, c(1)); monte(142, 104, 88, c(2)); break; }   // montanhas
    case 3: for (int i = 0; i < 5; ++i) { p.setBrush(i % 2 ? c(0) : c(1 + (i / 2 + 1) % 4)); p.drawEllipse(QPointF(100, 100), 78 - i * 15, 78 - i * 15); } p.setBrush(c(4)); p.drawEllipse(QPointF(100, 100), 6, 6); break;                              // disco
    case 4: { QPen k(c(4), 7); k.setCapStyle(Qt::RoundCap); p.setPen(k); for (int i = 0; i < 12; ++i) { const double x = 24 + (i % 4) * 50 + (i / 4 % 2) * 18, y = 28 + (i / 4) * 60 + (b(5 + i) % 18); p.drawLine(QPointF(x, y), QPointF(x - 11, y + 32)); } break; }       // chuva
    case 5: { p.setBrush(Qt::NoBrush); for (int i = 0; i < 4; ++i) { QPen k(c(1 + i), 17); k.setCapStyle(Qt::FlatCap); p.setPen(k); p.drawArc(QRectF(28 + i * 18, 50 + i * 18, 144 - i * 36, 144 - i * 36), 0, 180 * 16); } break; }              // arco-íris
    case 6: for (int i = 0; i < 7; ++i) { const double a = 34 + b(4 + i) % 106; p.setBrush(c(i % 3 == 0 ? 3 : i % 3 == 1 ? 2 : 4)); p.drawRoundedRect(QRectF(22 + i * 23, 100 - a / 2, 15, a), 7.5, 7.5); } break;                              // som
    default: { p.setBrush(c(1)); p.drawEllipse(QPointF(76, 78), 58, 58); p.setCompositionMode(QPainter::CompositionMode_SourceOver); p.setBrush(QColor(c(3).red(), c(3).green(), c(3).blue(), 225)); p.drawEllipse(QPointF(128, 98 + 12 * v), 50, 50); p.setBrush(QColor(c(2).red(), c(2).green(), c(2).blue(), 215)); p.drawEllipse(QPointF(84, 138), 38, 38); break; }   // bolas
    }
    return im;
}
QString Capas::arquivo(const QString &capa)
{
    if (capa.isEmpty()) return {}; const QString f = pasta() + QLatin1Char('/') + capa + q(".jpg"); if (QFile::exists(f)) return f;
    static QMutex trava[8]; QMutexLocker l(&trava[qHash(capa) % 8]); if (QFile::exists(f)) return f;
    QImage i = quadrada(procurar(acervo ? acervo->caminhoDaCapa(capa) : QString()), 640); if (i.isNull()) i = inventar(capa);
    if (i.hasAlphaChannel()) { QImage b(i.size(), QImage::Format_RGB32); b.fill(Qt::white); QPainter p(&b); p.drawImage(0, 0, i); p.end(); i = b; }
    const QString t = f + q(".novo"); if (!i.save(t, "JPG", 90)) return {}; QFile::rename(t, f); return f;
}
void Capas::esquecer(const QString &capa) { QFile::remove(pasta() + QLatin1Char('/') + capa + q(".jpg")); }
QColor Capas::cor(const QString &capa) { QImage i(arquivo(capa)); if (i.isNull()) return QColor(30, 40, 60); const QColor c = i.scaled(24, 24, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).scaled(1, 1, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).pixelColor(0, 0); return QColor::fromHsvF(qMax(0.f, c.hsvHueF()), qMin(1.f, c.hsvSaturationF() * 1.25f), qMin(.55f, c.valueF() * .8f)); }
QImage Capas::requestImage(const QString &id, QSize *t, const QSize &pedido)
{
    const QString capa = id.section(QLatin1Char('?'), 0, 0); double raio = 0, larg = 0; for (const QString &x : id.section(QLatin1Char('?'), 1).split(QLatin1Char('&'))) { if (x.startsWith(q("r="))) raio = x.mid(2).toDouble(); else if (x.startsWith(q("l="))) larg = x.mid(2).toDouble(); }
    const int lado = pedido.width() > 0 ? pedido.width() : 256; QImage i; { QImageReader r(arquivo(capa)); r.setScaledSize(QSize(lado, lado)); i = r.read(); }
    if (i.isNull()) i = inventar(capa).scaled(lado, lado, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    if (raio > 0 && larg > 0) { QImage f(lado, lado, QImage::Format_ARGB32_Premultiplied); f.fill(Qt::transparent); QPainter p(&f); p.setRenderHint(QPainter::Antialiasing); p.setPen(Qt::NoPen); p.setBrush(QBrush(i)); const double k = raio * lado / larg; p.drawRoundedRect(QRectF(0, 0, lado, lado), k, k); p.end(); i = f; }
    if (t) *t = i.size(); return i;
}
