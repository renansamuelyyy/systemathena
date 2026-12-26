#include "video.h"
#include <QDateTime>
#include <QTransform>
#include <cmath>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/display.h>
#include <libavutil/imgutils.h>
#include <libswscale/swscale.h>
}

namespace {
struct Aberto {
    AVFormatContext *f = nullptr;
    int v = -1;
    explicit Aberto(const QString &c)
    {
        av_log_set_level(AV_LOG_QUIET);
        if (avformat_open_input(&f, c.toUtf8().constData(), nullptr, nullptr) < 0) { f = nullptr; return; }
        if (avformat_find_stream_info(f, nullptr) >= 0) v = av_find_best_stream(f, AVMEDIA_TYPE_VIDEO, -1, -1, nullptr, 0);
    }
    ~Aberto() { if (f) avformat_close_input(&f); }
    int giro() const
    {
        const AVCodecParameters *p = f->streams[v]->codecpar;
        const AVPacketSideData *s = av_packet_side_data_get(p->coded_side_data, p->nb_coded_side_data, AV_PKT_DATA_DISPLAYMATRIX);
        if (!s) return 0;
        const double g = av_display_rotation_get(reinterpret_cast<const int32_t *>(s->data));
        return std::isnan(g) ? 0 : (int(std::lround(-g / 90.0)) * 90 % 360 + 360) % 360;
    }
};
}

extern "C" Q_DECL_EXPORT void athena_video_info(const QString &c, InfoVideo *r)
{
    Aberto a(c);
    if (!a.f) return;
    r->duracao = a.f->duration > 0 ? a.f->duration / 1000 : 0;      // música: só a duração
    if (a.v < 0) return;
    const AVCodecParameters *p = a.f->streams[a.v]->codecpar;
    r->w = p->width; r->h = p->height;
    const AVRational sar = a.f->streams[a.v]->sample_aspect_ratio;
    if (sar.num > 0 && sar.den > 0) r->w = int(int64_t(r->w) * sar.num / sar.den);
    if (a.giro() % 180) std::swap(r->w, r->h);
    r->duracao = a.f->duration > 0 ? a.f->duration / 1000 : 0;
    if (const AVDictionaryEntry *e = av_dict_get(a.f->metadata, "creation_time", nullptr, 0)) {
        const QDateTime d = QDateTime::fromString(QString::fromUtf8(e->value), Qt::ISODateWithMs);
        if (d.isValid() && d.date().year() > 1980) r->data = d.toMSecsSinceEpoch();
    }
    r->ok = r->w > 0 && r->h > 0;
}

extern "C" Q_DECL_EXPORT void athena_video_quadro(const QString &c, int lado, QImage *saida)
{
    Aberto a(c);
    if (!a.f || a.v < 0) return;
    AVStream *st = a.f->streams[a.v];
    const AVCodec *cod = avcodec_find_decoder(st->codecpar->codec_id);
    if (!cod) return;
    AVCodecContext *x = avcodec_alloc_context3(cod);
    avcodec_parameters_to_context(x, st->codecpar);
    x->thread_count = 1;
    if (avcodec_open2(x, cod, nullptr) >= 0) {
        // um pouco depois do começo (o primeiro quadro costuma ser preto)
        const int64_t alvo = a.f->duration > 0 ? qMin<int64_t>(a.f->duration / 5, 3 * int64_t(AV_TIME_BASE)) : 0;
        if (alvo > 0) av_seek_frame(a.f, -1, alvo, AVSEEK_FLAG_BACKWARD);
        AVPacket *pk = av_packet_alloc();
        AVFrame *q = av_frame_alloc();
        bool achou = false, fim = false;
        for (int n = 0; n < 600 && !achou; ++n) {
            if (!fim && av_read_frame(a.f, pk) < 0) { fim = true; avcodec_send_packet(x, nullptr); }
            if (!fim && pk->stream_index == a.v) avcodec_send_packet(x, pk);
            if (!fim) av_packet_unref(pk);
            const int r = avcodec_receive_frame(x, q);
            if (r == 0) achou = true;
            else if (fim) break;
        }
        if (achou && q->width > 0) {
            const AVRational sar = av_guess_sample_aspect_ratio(a.f, st, q);
            const double lw = sar.num > 0 && sar.den > 0 ? double(q->width) * sar.num / sar.den : q->width;
            const double f = qMin(1.0, double(lado) / qMax(lw, double(q->height)));
            const int w = qMax(2, int(std::lround(lw * f))), h = qMax(2, int(std::lround(q->height * f)));
            QImage img(w, h, QImage::Format_RGB32);
            if (SwsContext *s = sws_getContext(q->width, q->height, AVPixelFormat(q->format), w, h, AV_PIX_FMT_BGRA, SWS_BICUBIC, nullptr, nullptr, nullptr)) {
                uint8_t *d[4] = {img.bits(), nullptr, nullptr, nullptr};
                int l[4] = {int(img.bytesPerLine()), 0, 0, 0};
                sws_scale(s, q->data, q->linesize, 0, q->height, d, l);
                sws_freeContext(s);
                const int g = a.giro();
                *saida = g ? img.transformed(QTransform().rotate(g)) : img;
            }
        }
        av_frame_free(&q);
        av_packet_free(&pk);
    }
    avcodec_free_context(&x);
}
