#pragma once
// Junta os trechos da gravação num vídeo só: a imagem de cada trecho é copiada como veio (sem perder qualidade nem
// gastar tempo), o som do computador e o do microfone (quando ligado) são misturados e viram AAC, um trecho depois
// do outro (as pausas e as trocas do microfone viram trechos). Feito com as bibliotecas do FFmpeg que o sistema já
// tem (as mesmas do Qt Multimedia): nenhum programa a mais.
#include <QFile>
#include <QImage>
#include <QString>
#include <QStringList>
#include <algorithm>
#include <cstring>
#include <memory>
#include <cmath>
#include <vector>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/channel_layout.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
}

struct Trecho {
    QString video;
    QStringList sons;      // WAV 48 kHz, 16 bits, 2 canais (o do computador e, se ligado, o do microfone)
};

// WAV do pw-record: acha o bloco "data" e lê dali em diante (se a gravação foi cortada, lê até o fim do arquivo)
class LeitorWav
{
public:
    explicit LeitorWav(const QString &caminho) : m_f(caminho)
    {
        if (!m_f.open(QIODevice::ReadOnly)) return;
        char cab[12];
        if (m_f.read(cab, 12) != 12 || memcmp(cab, "RIFF", 4) || memcmp(cab + 8, "WAVE", 4)) return;
        while (true) {
            char id[4]; quint32 tam = 0;
            if (m_f.read(id, 4) != 4 || m_f.read(reinterpret_cast<char *>(&tam), 4) != 4) return;
            if (!memcmp(id, "fmt ", 4)) {
                QByteArray f = m_f.read(tam + (tam & 1));
                if (f.size() < 16) return;
                m_canais = *reinterpret_cast<const quint16 *>(f.constData() + 2);
                m_bits = *reinterpret_cast<const quint16 *>(f.constData() + 14);
            } else if (!memcmp(id, "data", 4)) {
                m_ok = m_canais >= 1 && m_bits == 16;
                return;
            } else if (!m_f.seek(m_f.pos() + tam + (tam & 1))) return;
        }
    }
    // soma até "quadros" quadros (estéreo, float) em "esq"/"dir"; devolve quantos leu
    int somar(float *esq, float *dir, int quadros)
    {
        if (!m_ok) return 0;
        m_buf.resize(size_t(quadros) * m_canais);
        const qint64 n = m_f.read(reinterpret_cast<char *>(m_buf.data()), qint64(m_buf.size()) * 2) / (2 * m_canais);
        for (qint64 i = 0; i < n; ++i) {
            const float a = m_buf[size_t(i) * m_canais] / 32768.f;
            const float b = m_canais > 1 ? m_buf[size_t(i) * m_canais + 1] / 32768.f : a;
            esq[i] += a; dir[i] += b;
        }
        return int(n);
    }
private:
    QFile m_f;
    int m_canais = 0, m_bits = 0;
    bool m_ok = false;
    std::vector<qint16> m_buf;
};

class Juntar
{
public:
    QString erro;
    double segundos = 0;
    QImage miniatura;

    bool fazer(const QList<Trecho> &trechos, const QString &saida)
    {
        const QByteArray s = QFile::encodeName(saida);
        if (avformat_alloc_output_context2(&m_out, nullptr, nullptr, s.constData()) < 0 || !m_out) return falha("não deu para criar o vídeo");
        bool ok = true;
        for (const Trecho &t : trechos) if (!(ok = trecho(t))) break;
        if (ok && m_vs) {
            ok = audioAte(m_alvo, true) && av_write_trailer(m_out) >= 0;
        }
        if (m_out && !(m_out->oformat->flags & AVFMT_NOFILE) && m_out->pb) avio_closep(&m_out->pb);
        avformat_free_context(m_out); m_out = nullptr;
        avcodec_free_context(&m_aac);
        av_frame_free(&m_quadro);
        if (ok && !m_vs) return falha("a gravação ficou vazia");
        return ok;
    }

private:
    bool falha(const QString &e) { erro = e; return false; }

    bool abrirSaida(AVStream *entrada)
    {
        m_vs = avformat_new_stream(m_out, nullptr);
        avcodec_parameters_copy(m_vs->codecpar, entrada->codecpar);
        m_vs->codecpar->codec_tag = 0;
        m_vs->time_base = entrada->time_base;
        const AVCodec *c = avcodec_find_encoder(AV_CODEC_ID_AAC);
        if (!c) return falha("sem o codificador de som (AAC)");
        m_aac = avcodec_alloc_context3(c);
        m_aac->sample_rate = 48000;
        av_channel_layout_default(&m_aac->ch_layout, 2);
        m_aac->sample_fmt = AV_SAMPLE_FMT_FLTP;
        m_aac->bit_rate = 160000;
        m_aac->time_base = AVRational{1, 48000};
        if (m_out->oformat->flags & AVFMT_GLOBALHEADER) m_aac->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
        if (avcodec_open2(m_aac, c, nullptr) < 0) return falha("não deu para abrir o codificador de som");
        m_as = avformat_new_stream(m_out, nullptr);
        avcodec_parameters_from_context(m_as->codecpar, m_aac);
        m_as->time_base = m_aac->time_base;
        m_quadro = av_frame_alloc();
        m_quadro->format = AV_SAMPLE_FMT_FLTP;
        m_quadro->nb_samples = m_aac->frame_size;
        av_channel_layout_copy(&m_quadro->ch_layout, &m_aac->ch_layout);
        m_quadro->sample_rate = 48000;
        av_frame_get_buffer(m_quadro, 0);
        if (!(m_out->oformat->flags & AVFMT_NOFILE) && avio_open(&m_out->pb, m_out->url, AVIO_FLAG_WRITE) < 0) return falha("não deu para gravar em Vídeos");
        AVDictionary *op = nullptr;
        av_dict_set(&op, "movflags", "+faststart", 0);
        const int r = avformat_write_header(m_out, &op);
        av_dict_free(&op);
        return r >= 0 || falha("não deu para começar o vídeo");
    }

    bool trecho(const Trecho &t)
    {
        AVFormatContext *in = nullptr;
        const QByteArray v = QFile::encodeName(t.video);
        if (avformat_open_input(&in, v.constData(), nullptr, nullptr) < 0) return true;   // trecho que não chegou a ter imagem: pula
        avformat_find_stream_info(in, nullptr);
        const int vi = av_find_best_stream(in, AVMEDIA_TYPE_VIDEO, -1, -1, nullptr, 0);
        if (vi < 0) { avformat_close_input(&in); return true; }
        AVStream *is = in->streams[vi];
        if (!m_vs && !abrirSaida(is)) { avformat_close_input(&in); return false; }
        m_leitores.clear();
        for (const QString &w : t.sons) m_leitores.push_back(std::make_unique<LeitorWav>(w));
        const int64_t inicioAudio = m_alvo;          // amostras de som já postas até o começo deste trecho
        int64_t base = AV_NOPTS_VALUE, fim = 0;
        AVPacket *p = av_packet_alloc();
        bool ok = true;
        while (ok && av_read_frame(in, p) >= 0) {
            if (p->stream_index != vi) { av_packet_unref(p); continue; }
            if (base == AV_NOPTS_VALUE) base = p->dts != AV_NOPTS_VALUE ? p->dts : p->pts;
            if (miniatura.isNull()) tirarMiniatura(is, p);
            fim = std::max<int64_t>(fim, (p->pts != AV_NOPTS_VALUE ? p->pts : p->dts) + p->duration - base);
            if (p->pts != AV_NOPTS_VALUE) p->pts -= base;
            if (p->dts != AV_NOPTS_VALUE) p->dts -= base;
            // o som acompanha a imagem (o arquivo fica intercalado, sem guardar o vídeo todo na memória)
            const double t0 = (p->dts != AV_NOPTS_VALUE ? p->dts : p->pts) * av_q2d(is->time_base);
            ok = audioAte(inicioAudio + int64_t(std::max(0.0, t0) * 48000), false);
            av_packet_rescale_ts(p, is->time_base, m_vs->time_base);
            if (p->pts != AV_NOPTS_VALUE) p->pts += m_vOffset;
            if (p->dts != AV_NOPTS_VALUE) p->dts += m_vOffset;
            p->stream_index = m_vs->index;
            p->pos = -1;
            if (ok && av_interleaved_write_frame(m_out, p) < 0) ok = falha("erro ao gravar o vídeo");
            av_packet_unref(p);
        }
        av_packet_free(&p);
        const double dur = base == AV_NOPTS_VALUE ? 0 : fim * av_q2d(is->time_base);
        segundos += dur;
        m_vOffset += av_rescale_q(fim, is->time_base, m_vs->time_base);
        avformat_close_input(&in);
        // o resto do som do trecho (ou silêncio, se o som acabou antes da imagem)
        return ok && audioAte(inicioAudio + int64_t(std::llround(dur * 48000)), false);
    }

    // põe som até a amostra "ate" (no tempo do vídeo final); "fim": esvazia o codificador
    bool audioAte(int64_t ate, bool fim)
    {
        if (!m_aac) return true;
        const int n = m_aac->frame_size;
        while (m_alvo < ate) {
            const int falta = int(std::min<int64_t>(ate - m_alvo, int64_t(n) - m_cheio));
            m_esq.resize(size_t(n)); m_dir.resize(size_t(n));
            std::fill(m_esq.begin() + m_cheio, m_esq.begin() + m_cheio + falta, 0.f);
            std::fill(m_dir.begin() + m_cheio, m_dir.begin() + m_cheio + falta, 0.f);
            for (auto &l : m_leitores) l->somar(m_esq.data() + m_cheio, m_dir.data() + m_cheio, falta);
            m_cheio += falta; m_alvo += falta;
            if (m_cheio == n && !enviar(n)) return false;
        }
        if (fim) {
            if (m_cheio > 0 && !enviar(m_cheio)) return false;
            return receber(true);
        }
        return true;
    }
    bool enviar(int quantos)
    {
        av_frame_make_writable(m_quadro);
        m_quadro->nb_samples = quantos;
        auto *e = reinterpret_cast<float *>(m_quadro->data[0]);
        auto *d = reinterpret_cast<float *>(m_quadro->data[1]);
        for (int i = 0; i < quantos; ++i) { e[i] = std::clamp(m_esq[size_t(i)], -1.f, 1.f); d[i] = std::clamp(m_dir[size_t(i)], -1.f, 1.f); }
        m_quadro->pts = m_pts; m_pts += quantos;
        m_cheio = 0;
        if (avcodec_send_frame(m_aac, m_quadro) < 0) return falha("erro no som");
        return receber(false);
    }
    bool receber(bool fim)
    {
        if (fim) avcodec_send_frame(m_aac, nullptr);
        AVPacket *p = av_packet_alloc();
        int r;
        while ((r = avcodec_receive_packet(m_aac, p)) >= 0) {
            av_packet_rescale_ts(p, m_aac->time_base, m_as->time_base);
            p->stream_index = m_as->index;
            if (av_interleaved_write_frame(m_out, p) < 0) { av_packet_free(&p); return falha("erro ao gravar o som"); }
        }
        av_packet_free(&p);
        return true;
    }

    // a primeira imagem do vídeo, pequena, para o aviso "Gravação salva"
    void tirarMiniatura(AVStream *is, const AVPacket *p)
    {
        if (!m_dec) {
            const AVCodec *c = avcodec_find_decoder(is->codecpar->codec_id);
            if (!c) { miniatura = QImage(1, 1, QImage::Format_RGB32); return; }
            m_dec = avcodec_alloc_context3(c);
            avcodec_parameters_to_context(m_dec, is->codecpar);
            if (avcodec_open2(m_dec, c, nullptr) < 0) { avcodec_free_context(&m_dec); miniatura = QImage(1, 1, QImage::Format_RGB32); return; }
        }
        if (++m_tentativas > 120) { avcodec_free_context(&m_dec); miniatura = QImage(1, 1, QImage::Format_RGB32); return; }
        avcodec_send_packet(m_dec, p);
        AVFrame *f = av_frame_alloc();
        if (avcodec_receive_frame(m_dec, f) >= 0) {
            const int w = 288, h = std::max(1, int(std::lround(288.0 * f->height / std::max(1, f->width))));
            SwsContext *sws = sws_getContext(f->width, f->height, AVPixelFormat(f->format), w, h, AV_PIX_FMT_RGB32, SWS_BICUBIC, nullptr, nullptr, nullptr);
            QImage img(w, h, QImage::Format_RGB32);
            uint8_t *dst[] = {img.bits()};
            const int linha[] = {int(img.bytesPerLine())};
            if (sws) { sws_scale(sws, f->data, f->linesize, 0, f->height, dst, linha); sws_freeContext(sws); miniatura = img; }
            avcodec_free_context(&m_dec);
        }
        av_frame_free(&f);
    }

    AVFormatContext *m_out = nullptr;
    AVStream *m_vs = nullptr, *m_as = nullptr;
    AVCodecContext *m_aac = nullptr, *m_dec = nullptr;
    AVFrame *m_quadro = nullptr;
    int64_t m_vOffset = 0, m_alvo = 0, m_pts = 0;
    int m_cheio = 0, m_tentativas = 0;
    std::vector<float> m_esq, m_dir;
    std::vector<std::unique_ptr<LeitorWav>> m_leitores;
};
