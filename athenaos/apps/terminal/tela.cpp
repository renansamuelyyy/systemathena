#include "tela.h"
#include "caixas.h"
#include <QClipboard>
#include <QCursor>
#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QFontMetricsF>
#include <QGlyphRun>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMimeData>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QStyleHints>
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <pty.h>
#include <pwd.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static QString q(const char *t) { return QString::fromUtf8(t); }
static constexpr int MAXIMO = 10000;        // linhas que dá para rolar
static const QRgb LETRA = 0xFFE8EAF2;
// as 16 cores do desenho (fundo escuro)
static const QRgb CORES[16] = {0xFF3A4054, 0xFFFF6B6B, 0xFF5EE08A, 0xFFFFC857, 0xFF7FB4FF, 0xFFC79BFF, 0xFF5FD7E0, 0xFFC9CEDB, 0xFF8B93A7, 0xFFFF8F8F, 0xFF8AF0AC, 0xFFFFD98A, 0xFFA6CBFF, 0xFFDBBDFF, 0xFF92E8EE, 0xFFFFFFFF};

Tela::Tela(QQuickItem *pai) : QQuickPaintedItem(pai)
{
    setAcceptedMouseButtons(Qt::LeftButton | Qt::RightButton | Qt::MiddleButton); setAcceptTouchEvents(true); setAcceptHoverEvents(true); setFlag(ItemAcceptsInputMethod); setFlag(ItemIsFocusScope, false); setCursor(Qt::IBeamCursor); setAntialiasing(true); setFillColor(Qt::transparent);
    m_vt = vterm_new(m_lin, m_col); vterm_set_utf8(m_vt, 1); vterm_output_set_callback(m_vt, [](const char *s, size_t n, void *u) { static_cast<Tela *>(u)->mandar(QByteArray(s, qsizetype(n))); }, this);
    m_scr = vterm_obtain_screen(m_vt); m_est = vterm_obtain_state(m_vt); static const VTermScreenCallbacks cb{&Tela::cDano, nullptr, &Tela::cCursor, &Tela::cProp, &Tela::cSino, nullptr, &Tela::cGuardar, &Tela::cVoltar, &Tela::cLimpou};
    vterm_screen_set_callbacks(m_scr, &cb, this); vterm_screen_enable_altscreen(m_scr, 1); vterm_screen_enable_reflow(m_scr, true); vterm_screen_set_damage_merge(m_scr, VTERM_DAMAGE_SCROLL); static const VTermStateFallbacks fb{nullptr, nullptr, &Tela::cOsc, nullptr, nullptr, nullptr, nullptr}; vterm_screen_set_unrecognised_fallbacks(m_scr, &fb, this);
    static const VTermSelectionCallbacks sel{&Tela::cArea, nullptr}; vterm_state_set_selection_callbacks(m_est, &sel, this, nullptr, 4096);
    VTermColor f, b; vterm_color_rgb(&f, 0xE8, 0xEA, 0xF2); vterm_color_rgb(&b, 20, 22, 32); vterm_screen_set_default_colors(m_scr, &f, &b); for (int i = 0; i < 16; ++i) { VTermColor c; vterm_color_rgb(&c, uint8_t(qRed(CORES[i])), uint8_t(qGreen(CORES[i])), uint8_t(qBlue(CORES[i]))); vterm_state_set_palette_color(m_est, i, &c); }
    vterm_screen_reset(m_scr, 1); m_curForma = 3; medirFonte();
    m_pisca.setInterval(530); connect(&m_pisca, &QTimer::timeout, this, [this] { m_curAceso = !m_curAceso; update(); }); m_olha.setInterval(700); connect(&m_olha, &QTimer::timeout, this, &Tela::olharProcesso);
    m_tam2.setSingleShot(true); m_tam2.setInterval(25); connect(&m_tam2, &QTimer::timeout, this, &Tela::ajustar); m_anda.setInterval(30); connect(&m_anda, &QTimer::timeout, this, [this] { const double y = m_ultimo.y(), d = y < 0 ? -y : y > height() ? height() - y : 0; if (d != 0) { setRolado(m_rolado + d * .6); aumentar(); } }); m_acha.setSingleShot(true); m_acha.setInterval(250); connect(&m_acha, &QTimer::timeout, this, &Tela::refazAchados);
}
Tela::~Tela()
{
    if (m_pid > 0) { const pid_t g = m_fd >= 0 ? tcgetpgrp(m_fd) : 0; if (g > 0 && g != m_pid) ::kill(-g, SIGHUP); ::kill(-m_pid, SIGHUP); ::kill(-m_pid, SIGCONT); } if (m_fd >= 0) ::close(m_fd); if (m_pid > 0) ::waitpid(m_pid, nullptr, WNOHANG); vterm_free(m_vt);
}

// ─── letras
void Tela::medirFonte()
{
    m_fonte = QFont(q("JetBrains Mono")); m_fonte.setPixelSize(m_tam); m_fonte.setStyleHint(QFont::Monospace); m_fonte.setHintingPreference(QFont::PreferNoHinting); m_fonte.setFeature("calt", 0);
    const double d = window() ? window()->effectiveDevicePixelRatio() : 1; for (int i = 0; i < 4; ++i) { QFont f = m_fonte; f.setBold(i & 1); f.setItalic(i & 2); m_rf[i] = QRawFont::fromFont(f); m_gl[i].clear(); }
    const QFontMetricsF m(m_fonte); m_lc = qMax(1., std::round(m.horizontalAdvance(QLatin1Char('M')) * d) / d); m_ah = std::round(m_tam * 1.72); m_base = std::round((m_ah - m.ascent() - m.descent()) / 2 + m.ascent());
}
void Tela::setTamanho(int t) { t = qBound(8, t, 40); if (t == m_tam) return; m_tam = t; medirFonte(); ajustar(); update(); Q_EMIT tamanhoMudou(); }
void Tela::itemChange(ItemChange c, const ItemChangeData &d) { if (c == ItemDevicePixelRatioHasChanged || c == ItemSceneChange) { QMetaObject::invokeMethod(this, [this] { medirFonte(); ajustar(); update(); }, Qt::QueuedConnection); } QQuickPaintedItem::itemChange(c, d); }
void Tela::geometryChange(const QRectF &n, const QRectF &a) { QQuickPaintedItem::geometryChange(n, a); if (n.size() != a.size()) m_tam2.start(); }
void Tela::ajustar()
{
    const int c = qMax(8, int((width() + .01) / m_lc)), l = qMax(2, int((height() + .01) / m_ah)); if (width() < 20 || height() < 20 || (c == m_col && l == m_lin)) return; m_col = c; m_lin = l; vterm_set_size(m_vt, l, c); vterm_screen_flush_damage(m_scr); if (m_fd >= 0) { winsize w{ushort(l), ushort(c), ushort(width()), ushort(height())}; ::ioctl(m_fd, TIOCSWINSZ, &w); } largar(); setRolado(m_rolado); if (!m_buscado.isEmpty()) m_acha.start(); update();
}

// ─── o processo
void Tela::iniciar(const QString &pasta, const QStringList &cmd)
{
    if (m_fd >= 0) return; ajustar(); const passwd *u = ::getpwuid(::getuid()); QByteArray shell = qgetenv("SHELL"); if (shell.isEmpty() && u) shell = u->pw_shell; if (shell.isEmpty()) shell = "/bin/bash"; const QByteArray onde = QFile::encodeName(QDir(pasta).exists() ? pasta : QDir::homePath());
    QList<QByteArray> a; for (const QString &x : cmd) a << x.toLocal8Bit(); m_script = !a.isEmpty(); if (a.size() == 1 && (a[0].contains(' ') || a[0].contains(';') || a[0].contains('|'))) a = {"/bin/sh", "-c", a[0]}; if (a.isEmpty()) a << shell; std::vector<char *> v; for (QByteArray &x : a) v.push_back(x.data()); v.push_back(nullptr);
    winsize w{ushort(m_lin), ushort(m_col), ushort(qMax(0., width())), ushort(qMax(0., height()))}; termios t{}; t.c_iflag = ICRNL | IXON | IUTF8 | BRKINT; t.c_oflag = OPOST | ONLCR; t.c_cflag = CREAD | CS8 | B38400; t.c_lflag = ISIG | ICANON | IEXTEN | ECHO | ECHOE | ECHOK | ECHOCTL | ECHOKE; const cc_t cc[][2] = {{VINTR, 3}, {VQUIT, 28}, {VERASE, 127}, {VKILL, 21}, {VEOF, 4}, {VSTART, 17}, {VSTOP, 19}, {VSUSP, 26}, {VREPRINT, 18}, {VWERASE, 23}, {VLNEXT, 22}, {VMIN, 1}, {VTIME, 0}}; for (const auto &x : cc) t.c_cc[x[0]] = x[1];
    m_pid = ::forkpty(&m_fd, nullptr, &t, &w);
    if (m_pid == 0) {
        for (int s : {SIGHUP, SIGINT, SIGQUIT, SIGTERM, SIGCHLD, SIGPIPE, SIGTSTP, SIGTTIN, SIGTTOU}) ::signal(s, SIG_DFL); sigset_t z; sigemptyset(&z); ::sigprocmask(SIG_SETMASK, &z, nullptr); for (int f = 3; f < 1024; ++f) ::close(f);
        if (::chdir(onde.constData()) != 0) (void)!::chdir("/"); ::setenv("TERM", "xterm-256color", 1); ::setenv("COLORTERM", "truecolor", 1); ::setenv("TERM_PROGRAM", "AthenaTerminal", 1); ::setenv("PWD", onde.constData(), 1); for (const char *e : {"QT_QPA_PLATFORMTHEME_ATHENA", "XDG_ACTIVATION_TOKEN", "DESKTOP_STARTUP_ID", "COLUMNS", "LINES", "WINDOWID"}) ::unsetenv(e); ::execvp(v[0], v.data()); const char *erro = "Não consegui abrir este programa\r\n"; (void)!::write(2, erro, strlen(erro)); ::_exit(127);
    }
    if (m_pid < 0) { m_fd = -1; return; } m_comecou = true; m_pasta = QFile::decodeName(onde); m_vida.start(); ::fcntl(m_fd, F_SETFL, ::fcntl(m_fd, F_GETFL) | O_NONBLOCK); ::fcntl(m_fd, F_SETFD, FD_CLOEXEC);
    m_ouve = new QSocketNotifier(m_fd, QSocketNotifier::Read, this); connect(m_ouve, &QSocketNotifier::activated, this, &Tela::ler); m_escreve = new QSocketNotifier(m_fd, QSocketNotifier::Write, this); m_escreve->setEnabled(false); connect(m_escreve, &QSocketNotifier::activated, this, [this] { mandar({}); }); m_olha.start(); QTimer::singleShot(150, this, &Tela::olharProcesso); Q_EMIT mudouProcesso();
}
void Tela::ler()
{
    char b[65536]; int voltas = 0; ssize_t n = 0; bool fim = false; while (voltas++ < 6) { n = ::read(m_fd, b, sizeof b); if (n > 0) { vterm_input_write(m_vt, b, size_t(n)); continue; } if (n == 0 || (errno != EAGAIN && errno != EINTR)) fim = true; break; }
    vterm_screen_flush_damage(m_scr); m_curAceso = true; if (m_pisca.isActive()) m_pisca.start(); if (!m_buscado.isEmpty() && !m_acha.isActive()) m_acha.start(); update(); Q_EMIT roladoMudou(); if (fim) fimDoProcesso();
}
void Tela::fimDoProcesso()
{
    if (m_fd < 0) return; m_ouve->setEnabled(false); m_ouve->deleteLater(); m_escreve->setEnabled(false); m_escreve->deleteLater(); m_ouve = m_escreve = nullptr; ::close(m_fd); m_fd = -1; m_olha.stop(); int st = 0; pid_t r = 0; for (int i = 0; i < 40 && (r = ::waitpid(m_pid, &st, WNOHANG)) == 0; ++i) ::usleep(5000); m_pid = -1; const int cod = r > 0 ? (WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st)) : 0; m_roda.clear(); m_demora = false; m_curVe = false; Q_EMIT mudouProcesso(); Q_EMIT terminou(cod, m_script && cod != 0 && m_vida.elapsed() < 4000); update();
}
void Tela::mandar(const QByteArray &b) { if (m_fd < 0) return; m_fila += b; while (!m_fila.isEmpty()) { const ssize_t n = ::write(m_fd, m_fila.constData(), size_t(m_fila.size())); if (n <= 0) break; m_fila.remove(0, n); } if (m_escreve) m_escreve->setEnabled(!m_fila.isEmpty()); }
void Tela::olharProcesso()
{
    if (m_fd < 0) return; const pid_t g = ::tcgetpgrp(m_fd); const auto antes = std::make_tuple(m_pasta, m_roda, m_demora); const bool so = g <= 0 || (g == m_pid && !m_script); { const QString c = QFile::symLinkTarget(q("/proc/%1/cwd").arg(m_pid)); if (!c.isEmpty()) m_pasta = c; }
    if (so) { if (!m_roda.isEmpty()) { const int s = int(m_desde.elapsed() / 1000); const QString n = m_roda; m_roda.clear(); m_grupo = 0; m_curForma = 3; update(); if (m_demora) QTimer::singleShot(120, this, [this, n, s] { Q_EMIT feito(n, s, m_ultimoCod); }); m_demora = false; } }
    else {
        if (g != m_grupo) { m_grupo = g; m_desde.start(); m_demora = m_conversou = false; m_ultimoCod = -1; }
        QFile f(q("/proc/%1/cmdline").arg(g)); QString nome; if (f.open(QIODevice::ReadOnly)) { QStringList a = QString::fromLocal8Bit(f.read(4096)).split(QChar(0), Qt::SkipEmptyParts); const auto base = [](const QString &x) { return x.section(QLatin1Char('/'), -1); }; static const QStringList leva{q("sudo"), q("env"), q("nice"), q("time"), q("nohup"), q("doas")}, inter{q("bash"), q("sh"), q("dash"), q("zsh"), q("python3"), q("python"), q("perl"), q("node"), q("ruby")}; while (a.size() > 1 && leva.contains(base(a[0]))) { a.removeFirst(); while (a.size() > 1 && a[0].startsWith(QLatin1Char('-'))) a.removeFirst(); } if (a.size() > 1 && inter.contains(base(a[0])) && !a[1].startsWith(QLatin1Char('-'))) a.removeFirst(); if (!a.isEmpty()) { nome = base(a[0]); if (nome.startsWith(QLatin1Char('-'))) nome.remove(0, 1); if (nome == q("ssh")) for (int i = 1; i < a.size(); ++i) if (!a[i].startsWith(QLatin1Char('-'))) { nome += QLatin1Char(' ') + a[i]; break; } } }
        if (nome.isEmpty()) { QFile k(q("/proc/%1/comm").arg(g)); if (k.open(QIODevice::ReadOnly)) nome = QString::fromUtf8(k.readAll()).trimmed(); } if (!nome.isEmpty()) m_roda = nome;
        // quem lê tecla por tecla (nano, ssh, python, less) está conversando com a pessoa: não é um comando que demora
        termios t; const bool conversa = m_alt || (::tcgetattr(m_fd, &t) == 0 && !(t.c_lflag & ICANON)); if (conversa) m_conversou = true; m_demora = !m_conversou && !m_script && m_desde.elapsed() > 3000;
    }
    if (antes != std::make_tuple(m_pasta, m_roda, m_demora) || m_demora) Q_EMIT mudouProcesso();
}
QString Tela::titulo() const { if (m_script && !m_roda.isEmpty()) return m_roda; if (m_roda.startsWith(q("ssh "))) return m_roda; if (m_pasta == QDir::homePath()) return m_roda.isEmpty() ? q("Início") : m_roda; return m_pasta == q("/") ? q("Computador") : m_pasta.section(QLatin1Char('/'), -1); }
void Tela::parar(bool forca) { if (m_fd < 0) return; const pid_t g = ::tcgetpgrp(m_fd); if (forca && g > 0 && g != m_pid) { if (::kill(-g, SIGKILL) != 0) mandar("\x1c"); } else mandar("\x03"); }

// ─── o que a libvterm conta
int Tela::cDano(VTermRect, void *) { return 1; }
int Tela::cCursor(VTermPos p, VTermPos, int v, void *u) { auto *t = static_cast<Tela *>(u); t->m_cur = p; t->m_curVe = v; return 1; }
int Tela::cSino(void *u) { Q_EMIT static_cast<Tela *>(u)->sino(); return 1; }
int Tela::cProp(VTermProp p, VTermValue *v, void *u)
{
    auto *t = static_cast<Tela *>(u); switch (p) { case VTERM_PROP_CURSORVISIBLE: t->m_curVe = v->boolean; break; case VTERM_PROP_CURSORBLINK: t->m_curPisca = v->boolean; break; case VTERM_PROP_CURSORSHAPE: t->m_curForma = t->m_comecou ? v->number : 3; break; case VTERM_PROP_MOUSE: t->m_rato = v->number; break; case VTERM_PROP_FOCUSREPORT: t->m_focoRel = v->boolean; break;
    case VTERM_PROP_ALTSCREEN: t->m_alt = v->boolean; t->m_rolado = 0; if (!v->boolean) t->m_curForma = 3; QMetaObject::invokeMethod(t, &Tela::olharProcesso, Qt::QueuedConnection); break; default: break; } return 1;
}
Cel Tela::celula(const VTermScreenCell &c) const
{
    Cel r; r.c = c.chars[0] == uint32_t(-1) ? 0 : c.chars[0]; r.junto = r.c ? c.chars[1] : 0; r.larg = quint8(qMax<int>(1, c.width)); r.at = quint8((c.attrs.bold ? 1 : 0) | (c.attrs.italic ? 2 : 0) | (c.attrs.underline ? 4 : 0) | (c.attrs.strike ? 8 : 0) | (c.attrs.conceal ? 16 : 0));
    const auto cor = [this](VTermColor k) { vterm_screen_convert_color_to_rgb(m_scr, &k); return qRgb(k.rgb.red, k.rgb.green, k.rgb.blue); }; const bool pf = VTERM_COLOR_IS_DEFAULT_FG(&c.fg), pb = VTERM_COLOR_IS_DEFAULT_BG(&c.bg); r.fg = pf ? LETRA : cor(c.fg); r.bg = pb ? 0 : cor(c.bg); if (c.attrs.reverse) { const QRgb f = r.fg; r.fg = pb ? qRgb(20, 22, 32) : r.bg; r.bg = f; } return r;
}
int Tela::cGuardar(int n, const VTermScreenCell *c, void *u)
{
    auto *t = static_cast<Tela *>(u); Linha l; int fim = n; while (fim > 0 && !c[fim - 1].chars[0] && VTERM_COLOR_IS_DEFAULT_BG(&c[fim - 1].bg) && !c[fim - 1].attrs.reverse) --fim; l.c.reserve(fim); for (int i = 0; i < fim; ++i) l.c << t->celula(c[i]); l.segue = n > 0 && c[n - 1].chars[0] != 0;
    t->m_velhas << l; if (t->m_velhas.size() > MAXIMO + 500) { t->m_velhas.remove(0, 500); t->m_perdidas += 500; } if (t->m_rolado > 0) t->m_rolado = qMin(t->m_rolado + t->m_ah, t->m_velhas.size() * t->m_ah); return 1;
}
int Tela::cVoltar(int n, VTermScreenCell *c, void *u)
{
    auto *t = static_cast<Tela *>(u); if (t->m_velhas.isEmpty()) return 0; const Linha l = t->m_velhas.takeLast(); VTermColor f, b; vterm_state_get_default_colors(t->m_est, &f, &b);
    for (int i = 0; i < n; ++i) { VTermScreenCell &o = c[i]; memset(&o, 0, sizeof o); o.width = 1; o.fg = f; o.bg = b; if (i >= l.c.size()) continue; const Cel &x = l.c[i]; o.chars[0] = x.c; o.chars[1] = x.junto; o.width = char(x.larg); o.attrs.bold = x.at & 1; o.attrs.italic = !!(x.at & 2); o.attrs.underline = !!(x.at & 4); o.attrs.strike = !!(x.at & 8); o.attrs.conceal = !!(x.at & 16); if (x.fg != LETRA) vterm_color_rgb(&o.fg, uint8_t(qRed(x.fg)), uint8_t(qGreen(x.fg)), uint8_t(qBlue(x.fg))); if (x.bg) vterm_color_rgb(&o.bg, uint8_t(qRed(x.bg)), uint8_t(qGreen(x.bg)), uint8_t(qBlue(x.bg))); }
    return 1;
}
int Tela::cLimpou(void *u) { auto *t = static_cast<Tela *>(u); t->m_perdidas += t->m_velhas.size(); t->m_velhas.clear(); t->m_rolado = 0; t->m_sel = false; return 1; }
int Tela::cOsc(int n, VTermStringFragment f, void *u) { auto *t = static_cast<Tela *>(u); if (n != 133) return 0; if (f.initial) t->m_oscs.clear(); t->m_oscs += QByteArray(f.str, qsizetype(f.len)); if (f.final && t->m_oscs.startsWith("D;")) t->m_ultimoCod = t->m_oscs.mid(2).toInt(); return 1; }
int Tela::cArea(VTermSelectionMask, VTermStringFragment f, void *u) { auto *t = static_cast<Tela *>(u); static QByteArray j; if (f.initial) j.clear(); j += QByteArray(f.str, qsizetype(f.len)); if (f.final && !j.isEmpty() && j.size() < 1 << 20) { QGuiApplication::clipboard()->setText(QString::fromUtf8(j)); (void)t; } return 1; }

// ─── linhas: as que rolaram, depois as da tela
Linha Tela::linha(qint64 i) const
{
    i -= m_perdidas; if (i < 0) return {}; if (i < m_velhas.size()) return m_velhas[i]; const int r = int(i - m_velhas.size()); if (r >= m_lin) return {}; Linha l; l.c.reserve(m_col); int fim = 0; for (int c = 0; c < m_col; ++c) { VTermScreenCell k; vterm_screen_get_cell(m_scr, {r, c}, &k); l.c << celula(k); if (k.chars[0] || l.c.last().bg) fim = c + 1; if (l.c.last().larg == 2 && c + 1 < m_col) { l.c << Cel{0, 0, l.c.last().fg, l.c.last().bg, 0, 0}; ++c; fim = c + 1; } } l.c.resize(fim); if (r + 1 < m_lin) if (const auto *in = vterm_state_get_lineinfo(m_est, r + 1)) l.segue = in->continuation; return l;
}
QString Tela::textoDe(const Linha &l) const { QString s; for (const Cel &c : l.c) { if (!c.larg) continue; if (!c.c) s += QLatin1Char(' '); else { s += QString::fromUcs4(&c.c, 1); if (c.junto) s += QString::fromUcs4(&c.junto, 1); } } return s; }
void Tela::setRolado(double r) { r = qBound(0., r, rolavel()); if (r == m_rolado) return; m_rolado = r; update(); Q_EMIT roladoMudou(); }
void Tela::mostrarFim() { setRolado(0); }
Tela::Pt Tela::em(const QPointF &p, bool meio) const { const qint64 l = qBound(m_perdidas, m_perdidas + m_velhas.size() + qint64(std::floor((p.y() - m_rolado) / m_ah)), total() - 1); return {l, qBound(0, int(std::floor(p.x() / m_lc + (meio ? .5 : 0))), m_col)}; }

// ─── desenhar
void Tela::desenharCaixa(QPainter *p, char32_t c, const QRectF &r, QRgb cor) const
{
    const QColor k = QColor::fromRgba(cor); const double fina = qMax(1., std::round(m_tam / 13.)), grossa = qMax(2., std::round(m_tam / 5.)); const double cx = std::floor(r.center().x() - fina / 2) + fina / 2, cy = std::floor(r.center().y() - fina / 2) + fina / 2;
    if (c >= 0x2580) {      // blocos e sombras
        const auto parte = [&](double x, double y, double w, double h) { p->fillRect(QRectF(r.x() + x * r.width(), r.y() + y * r.height(), w * r.width(), h * r.height()), k); };
        if (c == 0x2580) parte(0, 0, 1, .5); else if (c <= 0x2588) { const double h = (c - 0x2580) / 8.; parte(0, 1 - h, 1, h); } else if (c <= 0x258F) parte(0, 0, (0x2590 - c) / 8., 1); else if (c == 0x2590) parte(.5, 0, .5, 1); else if (c <= 0x2593) { QColor s = k; s.setAlphaF(float(c - 0x2590) * .25f); p->fillRect(r, s); } else if (c == 0x2594) parte(0, 0, 1, .125); else if (c == 0x2595) parte(.875, 0, .125, 1);
        else { static const uchar qd[] = {4, 8, 1, 13, 9, 7, 11, 2, 6, 14}; const int b = qd[c - 0x2596]; if (b & 1) parte(0, 0, .5, .5); if (b & 2) parte(.5, 0, .5, .5); if (b & 4) parte(0, .5, .5, .5); if (b & 8) parte(.5, .5, .5, .5); } return;
    }
    const int t = CAIXAS[c - 0x2500], tipo = t >> 8, e = t & 3, d = t >> 2 & 3, a = t >> 4 & 3, b = t >> 6 & 3;
    if (tipo == 3) { p->setPen(QPen(k, fina)); if (c != 0x2572) p->drawLine(r.bottomLeft(), r.topRight()); if (c != 0x2571) p->drawLine(r.topLeft(), r.bottomRight()); return; }
    if (tipo == 2) { const double R = r.width() / 2; QPainterPath q; const double x1 = d ? r.right() : r.left(), y1 = b ? r.bottom() : r.top(), sy = b ? 1 : -1; q.moveTo(cx, y1); q.lineTo(cx, cy + sy * R); q.quadTo(cx, cy, x1, cy); p->setPen(QPen(k, fina, Qt::SolidLine, Qt::FlatCap)); p->setBrush(Qt::NoBrush); p->drawPath(q); return; }
    const auto gr = [&](int n) { return n == 2 ? grossa : fina; }; const double g2 = qMax(1., fina); const double hor = qMax(gr(e), gr(d)), ver = qMax(gr(a), gr(b));
    const auto barra = [&](double x0, double y0, double x1, double y1) { p->fillRect(QRectF(x0, y0, x1 - x0, y1 - y0), k); };
    if (tipo == 1) { const int n = (c >= 0x254C) ? 2 : (c == 0x2504 || c == 0x2505 || c == 0x2506 || c == 0x2507) ? 3 : 4; if (e) for (int i = 0; i < n; ++i) { const double w = r.width() / n; barra(r.x() + i * w + w * .18, cy - hor / 2, r.x() + (i + 1) * w - w * .18, cy + hor / 2); } else for (int i = 0; i < n; ++i) { const double h = r.height() / n; barra(cx - ver / 2, r.y() + i * h + h * .18, cx + ver / 2, r.y() + (i + 1) * h - h * .18); } return; }
    const double off = g2 * 1.5; const double mv = (a == 3 || b == 3) ? off + g2 / 2 : (a || b) ? ver / 2 : 0, mh = (e == 3 || d == 3) ? off + g2 / 2 : (e || d) ? hor / 2 : 0;
    if (e) { if (e == 3) { barra(r.left(), cy - off - g2 / 2, cx + (a == 3 ? -off + g2 / 2 : mv), cy - off + g2 / 2); barra(r.left(), cy + off - g2 / 2, cx + (b == 3 ? -off + g2 / 2 : mv), cy + off + g2 / 2); } else barra(r.left(), cy - gr(e) / 2, cx + (d || a == 3 || b == 3 ? (a == 3 && b == 3 && !d ? -off + g2 / 2 : 0) : mv), cy + gr(e) / 2); }
    if (d) { if (d == 3) { barra(cx - (a == 3 ? -off + g2 / 2 : mv), cy - off - g2 / 2, r.right(), cy - off + g2 / 2); barra(cx - (b == 3 ? -off + g2 / 2 : mv), cy + off - g2 / 2, r.right(), cy + off + g2 / 2); } else barra(cx - (e || a == 3 || b == 3 ? (a == 3 && b == 3 && !e ? -off + g2 / 2 : 0) : mv), cy - gr(d) / 2, r.right(), cy + gr(d) / 2); }
    if (a) { if (a == 3) { barra(cx - off - g2 / 2, r.top(), cx - off + g2 / 2, cy + (e == 3 ? -off + g2 / 2 : mh)); barra(cx + off - g2 / 2, r.top(), cx + off + g2 / 2, cy + (d == 3 ? -off + g2 / 2 : mh)); } else barra(cx - gr(a) / 2, r.top(), cx + gr(a) / 2, cy + (b ? 0 : mh)); }
    if (b) { if (b == 3) { barra(cx - off - g2 / 2, cy - (e == 3 ? -off + g2 / 2 : mh), cx - off + g2 / 2, r.bottom()); barra(cx + off - g2 / 2, cy - (d == 3 ? -off + g2 / 2 : mh), cx + off + g2 / 2, r.bottom()); } else barra(cx - gr(b) / 2, cy - (a ? 0 : mh), cx + gr(b) / 2, r.bottom()); }
}
void Tela::paint(QPainter *p)
{
    const qint64 n0 = m_perdidas + m_velhas.size(); const int k0 = int(std::floor(-m_rolado / m_ah)), k1 = int(std::ceil((height() - m_rolado) / m_ah)); const auto [sa, sb] = trecho(); const bool sel = temSelecao(); p->setRenderHint(QPainter::TextAntialiasing);
    for (int k = k0; k < k1 && k < m_lin; ++k) {
        const qint64 i = n0 + k; if (i < m_perdidas) continue; const Linha l = linha(i); const double y = k * m_ah + m_rolado; const int nc = int(l.c.size());
        for (int c = 0; c < nc;) { const QRgb b = l.c[c].bg; int f = c + 1; while (f < nc && l.c[f].bg == b) ++f; if (b) p->fillRect(QRectF(c * m_lc, y, (f - c) * m_lc, m_ah), QColor::fromRgba(b | 0xFF000000)); c = f; }
        for (auto x = std::lower_bound(m_achados.cbegin(), m_achados.cend(), i, [](const Achado &a, qint64 v) { return a.l < v; }); x != m_achados.cend() && x->l == i; ++x) { const bool este = m_achado == int(x - m_achados.cbegin()); p->setPen(Qt::NoPen); p->setBrush(este ? QColor(255, 159, 10, 200) : QColor(255, 200, 87, 90)); p->drawRoundedRect(QRectF(x->c * m_lc - 1, y + 2, x->n * m_lc + 2, m_ah - 4), 4, 4); }
        if (sel && i >= sa.l && i <= sb.l) { const int c0 = i == sa.l ? sa.c : 0, c1 = i == sb.l ? sb.c : qMax(nc, 1); if (c1 > c0) p->fillRect(QRectF(c0 * m_lc, y, (c1 - c0) * m_lc, m_ah), QColor(90, 140, 255, 95)); }
        // letras: as da fonte vão juntas, na grade; as de fora (emoji, japonês), uma a uma
        QList<quint32> gi; QList<QPointF> gp; QRgb cor = 0; int est = -1; const auto solta = [&] { if (gi.isEmpty()) return; QGlyphRun g; g.setRawFont(m_rf[est]); g.setGlyphIndexes(gi); g.setPositions(gp); p->setPen(QColor::fromRgba(cor)); p->drawGlyphRun(QPointF(0, y + m_base), g); gi.clear(); gp.clear(); };
        for (int c = 0; c < nc; ++c) {
            const Cel &x = l.c[c]; if (x.at & (4 | 8)) { const QColor k2 = QColor::fromRgba(x.fg); if (x.at & 4) p->fillRect(QRectF(c * m_lc, y + m_base + 2, m_lc, 1), k2); if (x.at & 8) p->fillRect(QRectF(c * m_lc, y + m_base - m_tam * .3, m_lc, 1), k2); } if (!x.c || x.c == U' ' || x.at & 16 || !x.larg) continue;
            if (x.c >= 0x2500 && x.c < 0x25A0) { desenharCaixa(p, x.c, QRectF(c * m_lc, y, m_lc, m_ah), x.fg); continue; }
            const int e = x.at & 3; if (e != est || x.fg != cor) { solta(); est = e; cor = x.fg; } auto it = m_gl[e].constFind(x.c); if (it == m_gl[e].cend()) { const auto v = m_rf[e].glyphIndexesForString(QString::fromUcs4(&x.c, 1)); it = m_gl[e].insert(x.c, v.value(0)); }
            if (*it && !x.junto) { gi << *it; gp << QPointF(c * m_lc, 0); continue; } QString s = QString::fromUcs4(&x.c, 1); if (x.junto) s += QString::fromUcs4(&x.junto, 1); QFont f = m_fonte; f.setBold(e & 1); f.setItalic(e & 2); if (x.larg == 2) f.setPixelSize(int(m_tam * 1.05)); p->setFont(f); p->setPen(QColor::fromRgba(x.fg)); p->drawText(QRectF(c * m_lc - m_lc, y, x.larg * m_lc + 2 * m_lc, m_ah), Qt::AlignCenter | Qt::TextDontClip, s);
        }
        solta(); if (!m_link.isEmpty() && i >= m_l0.l && i <= m_l1.l) p->fillRect(QRectF((i == m_l0.l ? m_l0.c : 0) * m_lc, y + m_base + 3, ((i == m_l1.l ? m_l1.c : nc) - (i == m_l0.l ? m_l0.c : 0)) * m_lc, 1), QColor(0xA6, 0xCB, 0xFF));
    }
    // o cursor
    const double cy = m_cur.row * m_ah + m_rolado, cx = m_cur.col * m_lc; if (!m_pre.isEmpty()) { p->setFont(m_fonte); p->setPen(QColor::fromRgba(LETRA)); const double w = QFontMetricsF(m_fonte).horizontalAdvance(m_pre); p->fillRect(QRectF(cx, cy, w, m_ah), QColor(20, 22, 32)); p->drawText(QPointF(cx, cy + m_base), m_pre); p->fillRect(QRectF(cx, cy + m_base + 2, w, 1), QColor::fromRgba(LETRA)); }
    if (m_curVe && cy < height() && m_fd >= 0) { const QColor k(0x7F, 0xB4, 0xFF); if (!hasActiveFocus()) { p->setPen(QPen(QColor(127, 180, 255, 130), 1)); p->setBrush(Qt::NoBrush); if (m_curForma == 1) p->drawRect(QRectF(cx + .5, cy + 3.5, m_lc - 1, m_ah - 7)); else p->fillRect(QRectF(cx, cy + 3, 2, m_ah - 6), QColor(127, 180, 255, 110)); } else if (m_curAceso || !m_curPisca) { if (m_curForma == 1) { p->fillRect(QRectF(cx, cy + 2, m_lc, m_ah - 4), k); VTermScreenCell z; if (vterm_screen_get_cell(m_scr, m_cur, &z) && z.chars[0] && z.chars[0] != uint32_t(-1)) { const char32_t ch = z.chars[0]; p->setFont(m_fonte); p->setPen(QColor(20, 22, 32)); p->drawText(QPointF(cx, cy + m_base), QString::fromUcs4(&ch, 1)); } } else if (m_curForma == 2) p->fillRect(QRectF(cx, cy + m_base + 2, m_lc, 2), k); else p->fillRect(QRectF(cx, cy + 3, 2, m_ah - 6), k); } }
}

// ─── teclado
void Tela::escrever(const QString &t) { mostrarFim(); mandar(t.toUtf8()); }
void Tela::keyPressEvent(QKeyEvent *e)
{
    const auto m = e->modifiers(); const bool ctrl = m & Qt::ControlModifier, alt = m & Qt::AltModifier, sh = m & Qt::ShiftModifier; const int k = e->key(); e->accept(); Q_EMIT usou();
    if (m_fd < 0) { if (k == Qt::Key_Return || k == Qt::Key_Enter) Q_EMIT terminou(0, false); else e->ignore(); return; }
    if (sh && !ctrl && !alt && !m_alt) { if (k == Qt::Key_PageUp) { setRolado(m_rolado + height() * .9); return; } if (k == Qt::Key_PageDown) { setRolado(m_rolado - height() * .9); return; } if (k == Qt::Key_Home) { setRolado(rolavel()); return; } if (k == Qt::Key_End) { setRolado(0); return; } if (k == Qt::Key_Insert) { colar(); return; } }
    if (ctrl && !alt && (k == Qt::Key_C || k == Qt::Key_Insert) && temSelecao()) { copiar(); largar(); return; } if (ctrl && sh && k == Qt::Key_C) return; if (ctrl && !alt && k == Qt::Key_V && (sh || !m_alt)) { colar(); return; }
    const VTermModifier vm = VTermModifier((sh ? VTERM_MOD_SHIFT : 0) | (alt ? VTERM_MOD_ALT : 0) | (ctrl ? VTERM_MOD_CTRL : 0)); VTermKey vk = VTERM_KEY_NONE; const bool num = m & Qt::KeypadModifier;
    switch (k) { case Qt::Key_Up: vk = VTERM_KEY_UP; break; case Qt::Key_Down: vk = VTERM_KEY_DOWN; break; case Qt::Key_Left: vk = VTERM_KEY_LEFT; break; case Qt::Key_Right: vk = VTERM_KEY_RIGHT; break; case Qt::Key_Home: vk = VTERM_KEY_HOME; break; case Qt::Key_End: vk = VTERM_KEY_END; break; case Qt::Key_PageUp: vk = VTERM_KEY_PAGEUP; break; case Qt::Key_PageDown: vk = VTERM_KEY_PAGEDOWN; break; case Qt::Key_Insert: vk = VTERM_KEY_INS; break; case Qt::Key_Escape: vk = VTERM_KEY_ESCAPE; break; case Qt::Key_Tab: vk = VTERM_KEY_TAB; break; default: break; }
    if (k == Qt::Key_Backtab) { mostrarFim(); mandar("\x1b[Z"); return; } if (k == Qt::Key_Backspace) { mostrarFim(); mandar(ctrl ? "\x17" : alt ? "\x1b\x7f" : "\x7f"); return; } if (k == Qt::Key_Delete) { mostrarFim(); mandar(ctrl ? "\x1b" "d" : "\x1b[3~"); return; } if (k == Qt::Key_Return || k == Qt::Key_Enter) { mostrarFim(); mandar(alt ? "\x1b\r" : "\r"); QTimer::singleShot(80, this, &Tela::olharProcesso); return; }
    if (k >= Qt::Key_F1 && k <= Qt::Key_F12) vk = VTermKey(VTERM_KEY_FUNCTION(k - Qt::Key_F1 + 1)); if (vk != VTERM_KEY_NONE && !(num && !e->text().isEmpty() && e->text()[0].isPrint())) { mostrarFim(); if (vk == VTERM_KEY_ESCAPE) { mandar("\x1b"); return; } vterm_keyboard_key(m_vt, vk, vm); return; }
    QByteArray b; if (ctrl && !(m & Qt::GroupSwitchModifier)) { if (k >= Qt::Key_A && k <= Qt::Key_Z) b = QByteArray(1, char(k - Qt::Key_A + 1)); else if (k == Qt::Key_Space || k == Qt::Key_2 || k == Qt::Key_At) b = QByteArray(1, '\0'); else if (k == Qt::Key_BracketLeft) b = "\x1b"; else if (k == Qt::Key_Backslash) b = "\x1c"; else if (k == Qt::Key_BracketRight) b = "\x1d"; else if (k == Qt::Key_Slash || k == Qt::Key_Underscore || k == Qt::Key_Minus) b = "\x1f"; }
    if (b.isEmpty()) b = e->text().toUtf8(); if (b.isEmpty()) { e->ignore(); return; } if (alt && !(m & Qt::GroupSwitchModifier)) b.prepend('\x1b'); mostrarFim(); if (temSelecao()) largar(); mandar(b);
}
void Tela::inputMethodEvent(QInputMethodEvent *e) { m_pre = e->preeditString(); if (!e->commitString().isEmpty()) escrever(e->commitString()); e->accept(); update(); }
QVariant Tela::inputMethodQuery(Qt::InputMethodQuery qy) const { switch (qy) { case Qt::ImEnabled: return m_fd >= 0; case Qt::ImCursorRectangle: return QRectF(m_cur.col * m_lc, m_cur.row * m_ah + m_rolado, 2, m_ah); case Qt::ImHints: return int(Qt::ImhNoPredictiveText | Qt::ImhNoAutoUppercase); case Qt::ImFont: return m_fonte; default: return QQuickPaintedItem::inputMethodQuery(qy); } }
void Tela::focusInEvent(QFocusEvent *e) { QQuickPaintedItem::focusInEvent(e); m_curAceso = true; m_pisca.start(); if (m_focoRel) vterm_state_focus_in(m_est); update(); Q_EMIT focou(); }
void Tela::focusOutEvent(QFocusEvent *e) { QQuickPaintedItem::focusOutEvent(e); m_pisca.stop(); if (m_focoRel) vterm_state_focus_out(m_est); update(); }
void Tela::colar(bool pri) { const QMimeData *m = QGuiApplication::clipboard()->mimeData(pri && QGuiApplication::clipboard()->supportsSelection() ? QClipboard::Selection : QClipboard::Clipboard); if (!m) return; if (m->hasUrls() && !m->urls().isEmpty() && m->urls().first().isLocalFile()) { QStringList l; for (const QUrl &u : m->urls()) if (u.isLocalFile()) l << QLatin1Char('\'') + u.toLocalFile().replace(QLatin1Char('\''), q("'\\''")) + QLatin1Char('\''); colarTexto(l.join(QLatin1Char(' ')) + QLatin1Char(' ')); return; } colarTexto(m->text()); }
void Tela::colarTexto(const QString &t0) { QString t = t0; if (t.isEmpty() || m_fd < 0) return; t.replace(q("\r\n"), q("\r")).replace(QLatin1Char('\n'), QLatin1Char('\r')); t.remove(QChar(0x1b)); mostrarFim(); vterm_keyboard_start_paste(m_vt); mandar(t.toUtf8()); vterm_keyboard_end_paste(m_vt); }

// ─── escolher e copiar
QPair<Tela::Pt, Tela::Pt> Tela::trecho() const { return m_b < m_a ? QPair(m_b, m_a) : QPair(m_a, m_b); }
QString Tela::escolhido() const
{
    if (!temSelecao()) return {}; const auto [a, b] = trecho(); QString r; for (qint64 i = a.l; i <= b.l; ++i) { Linha l = linha(i); const bool segue = l.segue; const int n = int(l.c.size()), c0 = i == a.l ? qMin(a.c, n) : 0, c1 = i == b.l ? qMin(b.c, n) : n; l.c = l.c.mid(c0, qMax(0, c1 - c0)); QString t = textoDe(l); if (!(segue && i < b.l)) while (t.endsWith(QLatin1Char(' '))) t.chop(1); r += t; if (i < b.l && !segue) r += QLatin1Char('\n'); } return r;
}
bool Tela::copiar() { const QString t = escolhido(); if (t.isEmpty()) return false; QGuiApplication::clipboard()->setText(t); return true; }
void Tela::largar() { if (!m_sel) return; m_sel = false; update(); Q_EMIT selecaoMudou(); }
void Tela::escolherTudo() { qint64 u = total() - 1; while (u > m_perdidas && linha(u).c.isEmpty()) --u; m_a = {m_perdidas, 0}; m_b = {u, m_col}; m_sel = true; update(); Q_EMIT selecaoMudou(); }
void Tela::limpar() { cLimpou(this); if (m_fd >= 0 && !m_alt) mandar("\x0c"); update(); Q_EMIT roladoMudou(); }
void Tela::aumentar()
{
    const Pt p = em(m_ultimo, m_modo == 'c'); if (m_modo == 'c') { m_b = p; } else {
        const auto faixa = [this](Pt x) -> QPair<Pt, Pt> { if (m_modo == 'l') { Pt a{x.l, 0}, b{x.l, m_col}; while (a.l > m_perdidas && linha(a.l - 1).segue) --a.l; while (b.l + 1 < total() && linha(b.l).segue) ++b.l; return {a, b}; } const Linha l = linha(x.l); const auto dentro = [&](int c) { if (c < 0 || c >= l.c.size()) return false; const char32_t k = l.c[c].c; return k && k != U' ' && !QStringLiteral("\"'`()[]{}<>|;,│┃").contains(QString::fromUcs4(&k, 1)); }; int a = qMin(x.c, int(l.c.size())), b = a; if (!dentro(a)) return {{x.l, a}, {x.l, a + 1}}; while (dentro(a - 1)) --a; while (dentro(b)) ++b; return {{x.l, a}, {x.l, b}}; };
        const auto f = faixa(p); m_a = m_a0; m_b = m_b0; if (f.first < m_a0) { m_a = m_b0; m_b = f.first; } else if (m_b0 < f.second) m_b = f.second; }
    m_sel = true; update(); Q_EMIT selecaoMudou();
}
static VTermModifier vmod(Qt::KeyboardModifiers m) { return VTermModifier((m & Qt::ShiftModifier ? VTERM_MOD_SHIFT : 0) | (m & Qt::AltModifier ? VTERM_MOD_ALT : 0) | (m & Qt::ControlModifier ? VTERM_MOD_CTRL : 0)); }
void Tela::mousePressEvent(QMouseEvent *e)
{
    forceActiveFocus(Qt::MouseFocusReason); m_ultimo = e->position(); e->accept(); Q_EMIT usou();
    if (ratoDoPrograma(e->modifiers()) && e->button() != Qt::RightButton) { const Pt p = em(m_ultimo, false); vterm_mouse_move(m_vt, int(p.l - m_perdidas - m_velhas.size()), p.c, vmod(e->modifiers())); vterm_mouse_button(m_vt, e->button() == Qt::LeftButton ? 1 : 2, true, vmod(e->modifiers())); return; }
    if (e->button() == Qt::RightButton) { Q_EMIT menu(e->position().x(), e->position().y()); return; } if (e->button() == Qt::MiddleButton) { colar(true); return; } if (e->modifiers() & Qt::ControlModifier && !m_link.isEmpty()) { Q_EMIT linkMudou(); return; }
    m_cliques = m_clique.isValid() && m_clique.elapsed() < 420 ? m_cliques + 1 : 1; m_clique.start(); if (e->modifiers() & Qt::ShiftModifier && m_sel) { m_modo = 'c'; aumentar(); m_arrasta = true; return; }
    if (m_cliques == 1) { m_modo = 'c'; m_a = m_b = em(m_ultimo, true); m_sel = true; update(); Q_EMIT selecaoMudou(); } else { m_modo = m_cliques == 2 ? 'p' : 'l'; const Pt p = em(m_ultimo, false); m_a0 = m_b0 = p; aumentar(); m_a0 = m_a; m_b0 = m_b; if (m_modo == 'l') { m_a0 = trecho().first; m_b0 = trecho().second; } } m_arrasta = true;
}
void Tela::mouseDoubleClickEvent(QMouseEvent *e) { mousePressEvent(e); }
void Tela::mouseMoveEvent(QMouseEvent *e) { m_ultimo = e->position(); if (ratoDoPrograma(e->modifiers()) && !m_arrasta) { const Pt p = em(m_ultimo, false); vterm_mouse_move(m_vt, int(p.l - m_perdidas - m_velhas.size()), p.c, vmod(e->modifiers())); return; } if (!m_arrasta) return; aumentar(); const bool fora = m_ultimo.y() < 0 || m_ultimo.y() > height(); if (fora && !m_anda.isActive()) m_anda.start(); else if (!fora) m_anda.stop(); }
void Tela::mouseReleaseEvent(QMouseEvent *e)
{
    m_anda.stop(); if (!m_arrasta && ratoDoPrograma(e->modifiers()) && e->button() != Qt::RightButton) { vterm_mouse_button(m_vt, e->button() == Qt::LeftButton ? 1 : 2, false, vmod(e->modifiers())); return; }
    if (m_arrasta) { m_arrasta = false; if (temSelecao()) { if (QGuiApplication::clipboard()->supportsSelection()) QGuiApplication::clipboard()->setText(escolhido(), QClipboard::Selection); } else largar(); }
}
QString Tela::enderecoEm(const QPointF &pt, int *c0, int *c1, qint64 *l0) const
{
    const Pt p = em(pt, false); if (p.l < m_perdidas) return {}; static const QRegularExpression r(q("(https?|ftp|file)://[^\\s\"'<>|│]+")); const Linha l = linha(p.l); QString s; QList<int> col; for (int i = 0; i < l.c.size(); ++i) { const Cel &c = l.c[i]; if (!c.larg) continue; const QString t = c.c ? QString::fromUcs4(&c.c, 1) : q(" "); for (qsizetype j = 0; j < t.size(); ++j) col << i; s += t; }
    for (auto it = r.globalMatch(s); it.hasNext();) { const auto m = it.next(); QString u = m.captured(); while (!u.isEmpty() && QStringLiteral(".,;:!?)]}").contains(u.back())) u.chop(1); const int a = col.value(m.capturedStart()), b = col.value(m.capturedStart() + u.size() - 1) + 1; if (p.c >= a && p.c < b) { *c0 = a; *c1 = b; *l0 = p.l; return u; } } return {};
}
void Tela::hoverMoveEvent(QHoverEvent *e) { m_ultimo = e->position(); if (ratoDoPrograma(e->modifiers()) && m_rato == 3) { const Pt p = em(m_ultimo, false); vterm_mouse_move(m_vt, int(p.l - m_perdidas - m_velhas.size()), p.c, vmod(e->modifiers())); } int a = 0, b = 0; qint64 l = 0; const QString u = e->modifiers() & Qt::ControlModifier ? enderecoEm(m_ultimo, &a, &b, &l) : QString(); if (u != m_link) { m_link = u; m_l0 = {l, a}; m_l1 = {l, b}; setCursor(u.isEmpty() ? Qt::IBeamCursor : Qt::PointingHandCursor); update(); } }
void Tela::hoverLeaveEvent(QHoverEvent *) { if (!m_link.isEmpty()) { m_link.clear(); update(); } }
void Tela::rolarDedo(const QPointF &p, double dy)
{
    QWheelEvent w(p, mapToGlobal(p), QPoint(0, qRound(dy)), QPoint(), Qt::NoButton, Qt::NoModifier, Qt::NoScrollPhase, false); wheelEvent(&w);
}
void Tela::touchEvent(QTouchEvent *e)
{
    e->accept(); if (e->type() == QEvent::TouchCancel || e->points().isEmpty()) { m_dedoRola = false; return; }
    const QEventPoint &d = e->points().first(); const QPointF p = d.position();
    if (d.state() == QEventPoint::Pressed) { m_embalo.stop(); m_dedoY = p.y(); m_dedoV = 0; m_dedoRola = false; m_dedoT.start(); return; }
    if (d.state() == QEventPoint::Updated) {
        const double dy = p.y() - m_dedoY; if (!m_dedoRola && std::abs(p.y() - d.pressPosition().y()) < 10) return;
        if (std::abs(dy) < 1) return;
        m_dedoRola = true; const double ms = qMax<qint64>(1, m_dedoT.restart()); m_dedoV = .6 * m_dedoV + .4 * dy / ms; m_dedoY = p.y(); rolarDedo(p, dy); return;
    }
    if (d.state() != QEventPoint::Released) return;
    if (m_dedoRola) {
        m_dedoRola = false; if (m_dedoT.elapsed() > 80 || std::abs(m_dedoV) < .15) return;
        m_embalo.disconnect(this); connect(&m_embalo, &QTimer::timeout, this, [this, p] { m_dedoV *= .94; if (std::abs(m_dedoV) < .06) { m_embalo.stop(); return; } rolarDedo(p, m_dedoV * 16); }); m_embalo.start(16); return;
    }
    // um toque: o mesmo que um clique (dois escolhem a palavra; num programa que usa o mouse, vai para ele)
    QMouseEvent a(QEvent::MouseButtonPress, p, mapToScene(p), mapToGlobal(p), Qt::LeftButton, Qt::LeftButton, Qt::NoModifier); mousePressEvent(&a);
    QMouseEvent s(QEvent::MouseButtonRelease, p, mapToScene(p), mapToGlobal(p), Qt::LeftButton, Qt::NoButton, Qt::NoModifier); mouseReleaseEvent(&s);
}
void Tela::wheelEvent(QWheelEvent *e)
{
    e->accept(); const double d = !e->pixelDelta().isNull() ? e->pixelDelta().y() : e->angleDelta().y() / 120. * m_ah * 3; if (e->modifiers() & Qt::ControlModifier) { m_restoRoda += e->angleDelta().y(); if (std::abs(m_restoRoda) >= 120) { Q_EMIT zoom(m_restoRoda > 0 ? 1 : -1); m_restoRoda = 0; } return; }
    if (ratoDoPrograma(e->modifiers()) || m_alt) { m_restoRoda += d; const int n = int(m_restoRoda / m_ah); if (!n) return; m_restoRoda -= n * m_ah; if (ratoDoPrograma(e->modifiers())) { const Pt p = em(e->position(), false); vterm_mouse_move(m_vt, int(p.l - m_perdidas - m_velhas.size()), p.c, VTERM_MOD_NONE); for (int i = 0; i < qMin(5, std::abs(n)); ++i) vterm_mouse_button(m_vt, n > 0 ? 4 : 5, true, VTERM_MOD_NONE); } else for (int i = 0; i < std::abs(n); ++i) vterm_keyboard_key(m_vt, n > 0 ? VTERM_KEY_UP : VTERM_KEY_DOWN, VTERM_MOD_NONE); return; }
    setRolado(m_rolado + d);
}

// ─── procurar
void Tela::procurar(const QString &t) { m_buscado = t; m_achado = -1; refazAchados(); if (!m_achados.isEmpty()) proximo(true); }
void Tela::acabarProcura() { m_buscado.clear(); m_achados.clear(); m_achado = -1; update(); Q_EMIT acharMudou(); }
void Tela::refazAchados()
{
    const Achado velho = m_achados.value(m_achado, {-1, 0, 0}); m_achados.clear(); m_achado = -1; if (!m_buscado.isEmpty()) for (qint64 i = m_perdidas; i < total(); ++i) {
        const Linha l = linha(i); QString s; QList<int> col; for (int c = 0; c < l.c.size(); ++c) { if (!l.c[c].larg) continue; const QString t = l.c[c].c ? QString::fromUcs4(&l.c[c].c, 1) : q(" "); for (qsizetype j = 0; j < t.size(); ++j) col << c; s += t; }
        for (qsizetype k = s.indexOf(m_buscado, 0, Qt::CaseInsensitive); k >= 0; k = s.indexOf(m_buscado, k + m_buscado.size(), Qt::CaseInsensitive)) { const int a = col[k], b = col[k + m_buscado.size() - 1] + 1; if (velho.l == i && velho.c == a) m_achado = int(m_achados.size()); m_achados << Achado{i, a, b - a}; if (m_achados.size() > 20000) break; } }
    update(); Q_EMIT acharMudou();
}
void Tela::proximo(bool voltar) { if (m_achados.isEmpty()) return; const int n = int(m_achados.size()); m_achado = m_achado < 0 ? n - 1 : (m_achado + (voltar ? n - 1 : 1)) % n; const double y = (m_achados[m_achado].l - m_perdidas - m_velhas.size()) * m_ah + m_rolado; if (y < 0 || y > height() - 2 * m_ah) setRolado(m_rolado + height() * .4 - y); update(); Q_EMIT acharMudou(); }
