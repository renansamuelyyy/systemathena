// O ícone do Calendário com o dia de hoje: a folha em branco (do tema de ícones, em cada estilo) + o dia da semana e o número
// escritos aqui, nas mesmas medidas, letras e cores do ícone aprovado. O motion (a página que vira) recebe só o texto, de
// ontem e de hoje, e escreve nas páginas dele. Vira sozinho à meia-noite, também se o computador estava suspenso.
#pragma once
#include <QDate>
#include <QFont>
#include <QFontMetricsF>
#include <QIcon>
#include <QLinearGradient>
#include <QLocale>
#include <QObject>
#include <QPainter>
#include <QPainterPath>
#include <QSocketNotifier>
#include <functional>
#include <sys/timerfd.h>
#include <unistd.h>

namespace CalendarioVivo
{
constexpr double CORPO = 824.0 / 1024.0;      // o corpo do ícone dentro do quadrado (molde.py)
inline bool ehCalendario(const QString &icone) { return icone == QLatin1String("org.kde.merkuro.calendar") || icone == QLatin1String("office-calendar") || icone == QLatin1String("org.kde.kalendar") || icone == QLatin1String("athena-calendario"); }
inline QString tres(const QString &s) { QString t = s.toUpper(); t.remove(QLatin1Char('.')); return t.left(3); }

inline void linha(QPainter &p, const QString &t, int peso, double tam, double espaco, double x, double base, const QBrush &cor, bool centro = true)
{
    QFont f(QStringLiteral("Inter Display")); f.setPixelSize(int(tam)); f.setWeight(QFont::Weight(peso));
    f.setLetterSpacing(QFont::AbsoluteSpacing, espaco); f.setHintingPreference(QFont::PreferNoHinting);
    QPainterPath c; c.addText(0, 0, f, t);
    c.translate(centro ? x - QFontMetricsF(f).horizontalAdvance(t) / 2 : x, base);
    p.fillPath(c, cor);
}

// escreve o dia num quadrado de lado "lado"; corpo inteiro = o desenho ocupa o quadrado todo (motion), senão vai no molde do ícone
inline void escrever(QPainter &p, double lado, const QDate &d, bool escuro, bool classico, bool corpoInteiro)
{
    p.save(); p.setRenderHint(QPainter::Antialiasing);
    const QLocale l;
    if (classico) {        // a folhinha é inclinada; medidas no desenho de 512 px
        p.scale(lado / 512, lado / 512); p.translate(256, 256); p.rotate(-9.6); p.translate(-256, -256);
        linha(p, tres(l.toString(d, QStringLiteral("MMM"))), QFont::Medium, 59, 0, 94, 185, QColor(248, 246, 246), false);
        linha(p, QString::number(d.day()), QFont::Bold, 209, -4, 247, 375, QColor(38, 38, 38));
    } else {
        const double k = lado * (corpoInteiro ? 1 : CORPO) / 1024;
        p.translate(lado / 2, lado / 2); p.scale(k, k); p.translate(-512, -512);
        linha(p, tres(l.toString(d, QStringLiteral("ddd"))), QFont::DemiBold, 128, 10, 512, 318, escuro ? QColor(0xFF, 0x45, 0x3A) : QColor(0xFF, 0x1F, 0x2E));
        QLinearGradient g(0, 444, 0, 806);
        g.setColorAt(0, escuro ? QColor(0xFF, 0xFF, 0xFF) : QColor(0x2C, 0x2C, 0x2E)); g.setColorAt(1, escuro ? QColor(0xDC, 0xDC, 0xE0) : QColor(0x1C, 0x1C, 0x1E));
        linha(p, QString::number(d.day()), QFont::Normal, 500, -26, 512, 806, g);
    }
    p.restore();
}

// ícone inteiro; nulo se o tema não tem a folha em branco
inline QPixmap icone(const QSize &alvo, const QDate &d = QDate::currentDate())
{
    const QIcon base = QIcon::fromTheme(QStringLiteral("athena-calendario-vazio"));
    if (base.isNull()) return {};
    const QString tema = QIcon::themeName();
    const int L = qMax(alvo.width(), alvo.height()) * 4;      // desenha grande e reduz: número nítido em 54 px
    QImage im(L, L, QImage::Format_ARGB32_Premultiplied); im.fill(Qt::transparent);
    QPainter p(&im); p.setRenderHint(QPainter::SmoothPixmapTransform);
    p.drawPixmap(QRect(0, 0, L, L), base.pixmap(QSize(512, 512), 1.0));
    escrever(p, L, d, tema.contains(QLatin1String("Grafite")), tema.contains(QLatin1String("Classico")), false);
    p.end();
    return QPixmap::fromImage(im.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation));
}

// só o texto, de corpo inteiro, para o motion
inline QImage texto(int lado, const QDate &d)
{
    QImage im(lado * 4, lado * 4, QImage::Format_ARGB32_Premultiplied); im.fill(Qt::transparent);
    QPainter p(&im); escrever(p, lado * 4, d, false, false, true); p.end();
    return im.scaled(lado, lado, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
}

// chama "virou" à meia-noite e quando o relógio é acertado. É um relógio do núcleo: não acorda o processador à toa e
// dispara ao voltar da suspensão se a meia-noite já passou.
class Virada : public QObject
{
public:
    Virada(std::function<void()> virou, QObject *pai) : QObject(pai), m_virou(std::move(virou)), m_dia(QDate::currentDate())
    {
        m_fd = timerfd_create(CLOCK_REALTIME, TFD_NONBLOCK | TFD_CLOEXEC);
        if (m_fd < 0) return;
        auto *n = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
        connect(n, &QSocketNotifier::activated, this, [this] {
            quint64 v; [[maybe_unused]] auto r = ::read(m_fd, &v, sizeof v);     // ECANCELED = o relógio foi acertado
            const QDate h = QDate::currentDate();
            armar();
            if (h != m_dia) { m_dia = h; m_virou(); }
        });
        armar();
    }
    ~Virada() override { if (m_fd >= 0) ::close(m_fd); }
private:
    void armar()
    {
        itimerspec t{}; t.it_value.tv_sec = QDate::currentDate().addDays(1).startOfDay().toSecsSinceEpoch() + 1;
        timerfd_settime(m_fd, TFD_TIMER_ABSTIME | TFD_TIMER_CANCEL_ON_SET, &t, nullptr);
    }
    std::function<void()> m_virou; QDate m_dia; int m_fd = -1;
};
}
