#pragma once
// A conta que está sendo montada: uma lista de pedaços (números, sinais, funções) que vira o texto da tela e a conta de
// verdade (o motor é o mesmo da Busca, contas.h). As contas prontas ficam em contas_feitas.h.
#include <KConfigGroup>
#include <KSharedConfig>
#include <QClipboard>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include "contas.h"
#include "contas_feitas.h"

class Calculo : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString grande READ grande NOTIFY mudou)              // a linha grande: a conta enquanto se digita, depois o resultado
    Q_PROPERTY(QString pequena READ pequena NOTIFY mudou)            // a linha de cima: o resultado até aqui, depois a conta
    Q_PROPERTY(bool digitando READ digitando NOTIFY mudou)           // tem conta aberta: a tecla AC vira a de apagar um por um
    Q_PROPERTY(bool erro READ erro NOTIFY mudou)
    Q_PROPERTY(bool radianos READ radianos WRITE definirRadianos NOTIFY mudou)
    Q_PROPERTY(bool expandida READ expandida WRITE definirExpandida NOTIFY expandidaMudou)
    Q_PROPERTY(QVariantList contas READ contas NOTIFY contasMudaram)
public:
    explicit Calculo(QObject *pai = nullptr) : QObject(pai), m_cfg(KSharedConfig::openConfig(QStringLiteral("athena-calculadorarc"))->group(QStringLiteral("Janela")))
    {
        m_rad = m_cfg.readEntry("Radianos", false); m_exp = m_cfg.readEntry("Expandida", false);
        m_contas = ContasFeitas::ler();
        // a Busca também guarda contas ali, e pode haver duas calculadoras abertas
        QDir().mkpath(QFileInfo(ContasFeitas::arquivo()).path());
        m_vigia.addPath(QFileInfo(ContasFeitas::arquivo()).path());
        m_espera.setSingleShot(true); m_espera.setInterval(80);
        connect(&m_vigia, &QFileSystemWatcher::directoryChanged, &m_espera, qOverload<>(&QTimer::start));
        connect(&m_espera, &QTimer::timeout, this, &Calculo::reler);
    }
    bool digitando() const { return !m_pronta && !m_p.isEmpty(); }
    bool erro() const { return !m_erro.isEmpty(); }
    bool radianos() const { return m_rad; }
    void definirRadianos(bool s) { if (s == m_rad) return; m_rad = s; m_cfg.writeEntry("Radianos", s); m_cfg.sync(); Q_EMIT mudou(); }
    bool expandida() const { return m_exp; }
    void definirExpandida(bool s) { if (s == m_exp) return; m_exp = s; m_cfg.writeEntry("Expandida", s); m_cfg.sync(); Q_EMIT expandidaMudou(); }
    QVariantList contas() const { return m_contas; }

    QString grande() const { return !m_erro.isEmpty() ? m_erro : m_pronta ? m_resultado : m_p.isEmpty() ? QStringLiteral("0") : texto(m_p); }
    QString pequena() const
    {
        if (m_pronta || !m_erro.isEmpty()) return m_feita;
        if (!temConta(semPonta(m_p))) return {};
        const auto v = resolver(m_p); return v.first ? QStringLiteral("= ") + mostrar(*v.first, m_p) : QString();
    }

    // uma tecla: "0"…"9" "," "+" "−" "×" "÷" "=" "AC" "apaga" "±" "%" "(" ")" "x²" "x³" "xʸ" "√" "sen" "cos" "tan" "log" "ln" "π" "e" "1/x" "x!"
    Q_INVOKABLE void tecla(const QString &t)
    {
        if (!m_erro.isEmpty() && t != QLatin1String("=")) { if (t == QLatin1String("apaga")) { m_erro.clear(); m_p = m_antes; m_pronta = false; Q_EMIT mudou(); return; } limpar(); }
        static const QStringList sinais{QStringLiteral("+"), QStringLiteral("−"), QStringLiteral("×"), QStringLiteral("÷"), QStringLiteral("^")};
        if (t == QLatin1String("AC")) limpar();
        else if (t == QLatin1String("apaga")) apagar();
        else if (t == QLatin1String("=")) igual();
        else if (t.size() == 1 && t[0].isDigit()) digito(t);
        else if (t == QLatin1String(",")) virgula();
        else if (t == QStringLiteral("xʸ")) sinal(QStringLiteral("^"));
        else if (sinais.contains(t)) sinal(t);
        else if (t == QStringLiteral("±")) trocarSinal();
        else if (t == QLatin1String("%")) depoisDele(QStringLiteral("%"));
        else if (t == QStringLiteral("x²")) depoisDele(QStringLiteral("²"));
        else if (t == QStringLiteral("x³")) depoisDele(QStringLiteral("³"));
        else if (t == QLatin1String("x!")) depoisDele(QStringLiteral("!"));
        else if (t == QLatin1String("(")) { comecar(); m_p << QStringLiteral("("); }
        else if (t == QLatin1String(")")) { if (!m_pronta && abertos(m_p) > 0 && operando(m_p)) m_p << QStringLiteral(")"); }
        else if (t == QStringLiteral("π") || t == QLatin1String("e")) { comecar(); m_p << t; }
        else if (t == QStringLiteral("√")) antesDele(QStringLiteral("√"));
        else if (t == QLatin1String("1/x")) inverso();
        else antesDele(t + QLatin1Char('('));     // sen cos tan log ln
        Q_EMIT mudou();
    }
    Q_INVOKABLE void copiar() const { QGuiApplication::clipboard()->setText(paraCopiar(m_pronta ? m_resultado : m_p.isEmpty() ? QStringLiteral("0") : texto(m_p))); }
    Q_INVOKABLE void copiarTexto(const QString &t) const { QGuiApplication::clipboard()->setText(paraCopiar(t)); }
    // cola um número ou uma conta inteira ("1.250 + 380")
    Q_INVOKABLE bool colar()
    {
        const QStringList p = ler(QGuiApplication::clipboard()->text().trimmed().left(300));
        if (p.isEmpty()) return false;
        if (!m_erro.isEmpty()) limpar();
        if (p.size() == 1 && ehNumero(p[0])) { if (m_pronta) limpar(); if (!m_p.isEmpty() && ehNumero(m_p.last())) m_p.removeLast(); else comecar(); m_p << p[0]; }
        else { limpar(); m_p = p; }
        Q_EMIT mudou(); return true;
    }
    // clicar numa conta da lista: ela volta para a tela já pronta, e dá para continuar a partir do resultado
    Q_INVOKABLE void reabrir(const QString &conta, const QString &resultado, const QVariant &valor)
    {
        const std::optional<double> n = valor.isValid() ? std::optional<double>(valor.toDouble()) : valorDe(resultado);
        limpar(); m_feita = conta; m_resultado = resultado; m_pronta = true;
        m_valor = n.value_or(0); m_p = QStringList{cru(m_valor)};
        Q_EMIT mudou();
    }
    Q_INVOKABLE void apagarConta(int i) { ContasFeitas::apagar(i); reler(); }
    Q_INVOKABLE void apagarTudo() { ContasFeitas::apagarTudo(); reler(); }

Q_SIGNALS:
    void mudou();
    void expandidaMudou();
    void contasMudaram();

private:
    static bool ehNumero(const QString &p) { return !p.isEmpty() && (p[0].isDigit() || (p.size() > 1 && p[0] == QChar(0x2212) && p[1].isDigit())); }
    static bool ehSinal(const QString &p) { return p == QLatin1String("+") || p == QStringLiteral("−") || p == QStringLiteral("×") || p == QStringLiteral("÷") || p == QLatin1String("^"); }
    static bool ehDepois(const QString &p) { return p == QLatin1String("%") || p == QStringLiteral("²") || p == QStringLiteral("³") || p == QLatin1String("!"); }
    static bool abre(const QString &p) { return p.endsWith(QLatin1Char('(')); }
    static bool operando(const QStringList &l) { return !l.isEmpty() && (ehNumero(l.last()) || ehDepois(l.last()) || l.last() == QLatin1String(")") || l.last() == QStringLiteral("π") || l.last() == QLatin1String("e")); }
    static int abertos(const QStringList &l) { int n = 0; for (const QString &p : l) n += abre(p) ? 1 : p == QLatin1String(")") ? -1 : 0; return n; }
    static bool temConta(const QStringList &l) { return l.size() > 1 || (l.size() == 1 && !ehNumero(l[0])); }
    static double numeroDe(const QString &p) { QString s = p; s.replace(QChar(0x2212), QLatin1Char('-')).replace(QLatin1Char(','), QLatin1Char('.')); return s.toDouble(); }
    // o número com todas as casas que valem, para continuar a conta sem arredondar
    static QString cru(double v)
    {
        if (v == 0) return QStringLiteral("0");
        const int casas = qBound(0, 15 - int(std::ceil(std::log10(std::fabs(v)))), 60);
        QString s = QString::number(v, 'f', casas);
        if (s.contains(QLatin1Char('.'))) { while (s.endsWith(QLatin1Char('0'))) s.chop(1); if (s.endsWith(QLatin1Char('.'))) s.chop(1); }
        return s.replace(QLatin1Char('.'), QLatin1Char(',')).replace(QLatin1Char('-'), QChar(0x2212));
    }
    static QString bonito(double v)      // com sinal de menos de verdade e, nos enormes, potência de dez
    {
        QString s = std::fabs(v) >= 1e15 || (v != 0 && std::fabs(v) < 1e-9) ? Contas::br().toString(v, 'g', 10) : Contas::numero(v);
        const int e = int(s.indexOf(QLatin1Char('E'), 0, Qt::CaseInsensitive));
        if (e > 0) { const int x = s.mid(e + 1).toInt(); s = s.left(e) + QStringLiteral(" × 10") + elevado(QString::number(x).replace(QLatin1Char('-'), QChar(0x2212))); }
        return s.replace(QLatin1Char('-'), QChar(0x2212));
    }
    static QString milhares(const QString &p)
    {
        const bool neg = p.startsWith(QChar(0x2212)); QString s = neg ? p.mid(1) : p;
        const int v = s.indexOf(QLatin1Char(',')); QString inteiro = v < 0 ? s : s.left(v); const QString resto = v < 0 ? QString() : s.mid(v);
        for (int i = int(inteiro.size()) - 3; i > 0; i -= 3) inteiro.insert(i, QLatin1Char('.'));
        return (neg ? QString(QChar(0x2212)) : QString()) + inteiro + resto;
    }
    static QString elevado(const QString &p) { QString r; for (const QChar c : p) { if (c == QChar(0x2212)) r += QChar(0x207B); else if (c.isDigit()) r += QStringLiteral("⁰¹²³⁴⁵⁶⁷⁸⁹")[c.digitValue()]; else return {}; } return r; }
    static QString texto(const QStringList &l)
    {
        QString r;
        for (int i = 0; i < l.size(); ++i) {
            const QString &p = l[i];
            if (p == QLatin1String("^")) {
                const QString e = i + 1 < l.size() && ehNumero(l[i + 1]) ? elevado(l[i + 1]) : QString();
                if (!e.isEmpty()) { r += e; ++i; } else r += QLatin1Char('^');
            } else if (ehSinal(p)) r += (i ? QStringLiteral(" ") : QString()) + p + (i ? QStringLiteral(" ") : QString());
            else if (p == QStringLiteral("√")) r += QStringLiteral("√ ");
            else if (ehNumero(p)) {
                // número grande que veio de um resultado: na tela, arredondado como o resultado
                const QString n = p.size() > 13 ? bonito(numeroDe(p)) : milhares(p);
                const bool cerca = p.startsWith(QChar(0x2212)) && ((i > 0 && !abre(l[i - 1])) || (i + 1 < l.size() && (ehDepois(l[i + 1]) || l[i + 1] == QLatin1String("^"))));
                r += cerca ? QLatin1Char('(') + n + QLatin1Char(')') : n;
            } else r += p;
        }
        return r;
    }
    static QStringList semPonta(QStringList l) { while (!l.isEmpty() && (ehSinal(l.last()) || abre(l.last()) || l.last() == QStringLiteral("√"))) l.removeLast(); return l; }     // "480 +" vale 480
    static QString paraMotor(QStringList l)
    {
        l = semPonta(l);
        for (int n = abertos(l); n > 0; --n) l << QStringLiteral(")");
        QString s;
        for (const QString &p : l) {
            if (ehNumero(p)) s += p.startsWith(QChar(0x2212)) ? QStringLiteral("(-") + p.mid(1) + QLatin1Char(')') : p;
            else if (p == QStringLiteral("×")) s += QLatin1Char('*');
            else if (p == QStringLiteral("÷")) s += QLatin1Char('/');
            else if (p == QStringLiteral("−")) s += QLatin1Char('-');
            else if (p == QStringLiteral("π")) s += QStringLiteral(" pi ");
            else if (p == QLatin1String("e")) s += QStringLiteral(" e ");
            else s += QString(p).replace(QChar(0x2212), QLatin1Char('-'));
        }
        return s;
    }
    std::pair<std::optional<double>, QString> resolver(const QStringList &l) const
    {
        const QString s = paraMotor(l); if (s.isEmpty()) return {};
        Contas::Leitor m(s); if (m_rad) m.grau = 1;
        const auto v = m.tudo();
        if (v) return {v, {}};
        return {std::nullopt, m.motivo == Contas::Leitor::Zero ? QStringLiteral("Não dá para dividir por zero") : m.motivo == Contas::Leitor::Dominio ? QStringLiteral("Não tem resultado") : QStringLiteral("Número grande demais")};
    }
    // contas de dinheiro (todo número quebrado com duas casas) mostram os centavos: 89,90 × 4 = 359,60
    static QString mostrar(double v, const QStringList &l)
    {
        bool centavos = false;
        for (const QString &p : l) { if (!ehNumero(p)) { if (!ehSinal(p) && p != QLatin1String("(") && p != QLatin1String(")")) { centavos = false; break; } continue; } const int x = p.indexOf(QLatin1Char(',')); if (x >= 0) { centavos = p.size() - x - 1 == 2; if (!centavos) break; } }
        const double c = v * 100;
        const QString r = centavos && std::fabs(v) < 1e12 && std::fabs(c - std::round(c)) < 1e-6 * std::max(1., std::fabs(c)) && std::floor(v) != v ? Contas::br().toString(v, 'f', 2) : bonito(v);
        return QString(r).replace(QLatin1Char('-'), QChar(0x2212));
    }
    static QString paraCopiar(QString s) { static const QRegularExpression so(QStringLiteral("^\\x{2212}?[\\d.]+(,\\d+)?$")); if (so.match(s).hasMatch()) s.remove(QLatin1Char('.')).replace(QChar(0x2212), QLatin1Char('-')); return s; }
    static std::optional<double> valorDe(QString s)
    {
        static const QRegularExpression n(QStringLiteral("[\\x{2212}-]?\\d[\\d.]*(,\\d+)?")); const auto m = n.match(s); if (!m.hasMatch()) return std::nullopt;
        return numeroDe(m.captured(0).remove(QLatin1Char('.')).replace(QLatin1Char('-'), QChar(0x2212)));
    }
    // onde começa o último valor ("8 + sen(30)²" → a posição do "sen(")
    static int inicio(const QStringList &l)
    {
        int i = int(l.size()) - 1;
        while (i > 0 && ehDepois(l[i])) --i;
        if (i >= 0 && l[i] == QLatin1String(")")) { int n = 0; for (; i >= 0; --i) { if (l[i] == QLatin1String(")")) ++n; else if (abre(l[i]) && --n == 0) break; } }
        while (i > 0 && l[i - 1] == QStringLiteral("√")) --i;
        return qMax(0, i);
    }
    static QStringList ler(const QString &t)
    {
        QStringList l; int i = 0; const QString s = t;
        while (i < s.size()) {
            const QChar c = s[i];
            if (c.isSpace() || c == QLatin1Char('=')) { ++i; continue; }
            if (c.isDigit() || ((c == QLatin1Char(',') || c == QLatin1Char('.')) && i + 1 < s.size() && s[i + 1].isDigit())) {
                int j = i; while (j < s.size() && (s[j].isDigit() || s[j] == QLatin1Char('.') || s[j] == QLatin1Char(','))) ++j;
                const auto v = Contas::lerNumero(s.mid(i, j - i)); if (!v || operando(l)) return {}; l << cru(*v); i = j; continue;
            }
            if (c == QLatin1Char('+')) l << QStringLiteral("+");
            else if (c == QLatin1Char('-') || c == QChar(0x2212)) l << QStringLiteral("−");
            else if (c == QLatin1Char('*') || c == QChar(0x00D7) || c == QLatin1Char('x') || c == QLatin1Char('X')) l << QStringLiteral("×");
            else if (c == QLatin1Char('/') || c == QChar(0x00F7) || c == QLatin1Char(':')) l << QStringLiteral("÷");
            else if (c == QLatin1Char('^') || c == QLatin1Char('(') || c == QLatin1Char(')') || c == QLatin1Char('%') || c == QLatin1Char('!') || c == QChar(0x00B2) || c == QChar(0x00B3) || c == QChar(0x221A) || c == QChar(0x03C0)) l << QString(c);
            else if (c == QLatin1Char('R') && s.mid(i, 2) == QLatin1String("R$")) ++i;
            else return {};
            ++i;
        }
        return Contas::Leitor(paraMotor(l)).tudo() ? l : QStringList();
    }

    void limpar() { m_p.clear(); m_antes.clear(); m_erro.clear(); m_feita.clear(); m_resultado.clear(); m_pronta = false; m_repete.clear(); }
    // antes de um valor novo: depois do "=" começa outra conta; logo depois de outro valor, é vezes
    void comecar() { if (m_pronta) limpar(); if (operando(m_p)) m_p << QStringLiteral("×"); }
    void continuar() { if (m_pronta) { const QString v = cru(m_valor); limpar(); m_p << v; } }
    void digito(const QString &d)
    {
        if (m_pronta) limpar();
        if (!m_p.isEmpty() && ehNumero(m_p.last())) {
            QString &n = m_p.last();
            int alg = 0; for (const QChar c : n) alg += c.isDigit(); if (alg >= 15) return;
            if (n == QLatin1String("0")) n = d; else if (n == QStringLiteral("−0")) n = QStringLiteral("−") + d; else n += d;
        } else { comecar(); m_p << d; }
    }
    void virgula()
    {
        if (m_pronta) limpar();
        if (!m_p.isEmpty() && ehNumero(m_p.last())) { if (!m_p.last().contains(QLatin1Char(','))) m_p.last() += QLatin1Char(','); }
        else { comecar(); m_p << QStringLiteral("0,"); }
    }
    void arrumar() { if (!m_p.isEmpty() && ehNumero(m_p.last()) && m_p.last().endsWith(QLatin1Char(','))) m_p.last().chop(1); }
    void sinal(const QString &s)
    {
        continuar(); arrumar();
        if (s == QLatin1String("^")) cercar();
        if (m_p.isEmpty() || (abre(m_p.last()) || m_p.last() == QStringLiteral("√"))) { if (s == QStringLiteral("−") && (m_p.isEmpty() || abre(m_p.last()))) m_p << s; else if (m_p.isEmpty()) m_p << QStringLiteral("0") << s; return; }
        if (ehSinal(m_p.last())) { if (m_p.size() == 1 || abre(m_p[m_p.size() - 2])) return; m_p.last() = s; } else m_p << s;
    }
    // (3²)² e não 3²²
    void cercar() { if (m_p.isEmpty() || !(m_p.last() == QStringLiteral("²") || m_p.last() == QStringLiteral("³") || (m_p.size() > 1 && m_p[m_p.size() - 2] == QLatin1String("^")))) return; int i = inicio(m_p); if (i > 1 && m_p[i - 1] == QLatin1String("^")) i = inicio(m_p.mid(0, i - 1)); m_p.insert(i, QStringLiteral("(")); m_p << QStringLiteral(")"); }
    void depoisDele(const QString &d) { continuar(); arrumar(); if (!operando(m_p)) return; if (d != QLatin1String("%")) cercar(); m_p << d; }
    void antesDele(const QString &f)
    {
        continuar(); arrumar();
        if (!operando(m_p)) { m_p << f; return; }
        const int i = inicio(m_p); const bool raiz = f == QStringLiteral("√");
        const bool simples = i == m_p.size() - 1 || (m_p[i] == QLatin1String("(") && m_p.last() == QLatin1String(")"));
        if (raiz && simples) m_p.insert(i, f);
        else if (!raiz && m_p[i] == QLatin1String("(") && m_p.last() == QLatin1String(")")) m_p[i] = f;
        else { if (raiz) { m_p.insert(i, QStringLiteral("(")); m_p.insert(i, f); } else m_p.insert(i, f); m_p << QStringLiteral(")"); }
    }
    void inverso()
    {
        continuar(); arrumar();
        if (!operando(m_p)) { m_p << QStringLiteral("1") << QStringLiteral("÷"); return; }
        const int i = inicio(m_p); const bool so = i == 0, simples = i == m_p.size() - 1 || (abre(m_p[i]) && m_p.last() == QLatin1String(")"));
        QStringList v = m_p.mid(i); m_p = m_p.mid(0, i);
        if (!so) m_p << QStringLiteral("(");
        m_p << QStringLiteral("1") << QStringLiteral("÷"); if (!simples) m_p << QStringLiteral("("); m_p += v; if (!simples) m_p << QStringLiteral(")");
        if (!so) m_p << QStringLiteral(")");
    }
    void trocarSinal()
    {
        continuar();
        if (m_p.isEmpty()) { m_p << QStringLiteral("−0"); return; }
        if (ehNumero(m_p.last())) { QString &n = m_p.last(); n = n.startsWith(QChar(0x2212)) ? n.mid(1) : QStringLiteral("−") + n; return; }
        if (!operando(m_p)) { if (ehSinal(m_p.last()) && m_p.size() > 1) m_p << QStringLiteral("−0"); return; }
        const int i = inicio(m_p);
        if (m_p[i] == QStringLiteral("−(") ) { m_p[i] = QStringLiteral("("); return; }
        if (m_p[i] == QLatin1String("(") && m_p.last() == QLatin1String(")")) { m_p[i] = QStringLiteral("−("); return; }
        m_p.insert(i, QStringLiteral("−(")); m_p << QStringLiteral(")");
    }
    void apagar()
    {
        if (m_pronta) { limpar(); return; }
        if (m_p.isEmpty()) return;
        if (ehNumero(m_p.last()) && m_p.last().size() > 1 && m_p.last().size() <= 16) { m_p.last().chop(1); if (m_p.last() == QStringLiteral("−")) m_p.removeLast(); }
        else m_p.removeLast();
    }
    void igual()
    {
        if (!m_erro.isEmpty()) return;
        if (m_pronta) { if (m_repete.isEmpty()) return; const QStringList r = m_repete; const QString v = cru(m_valor); limpar(); m_p = QStringList{v} + r; }      // "=" de novo repete a última parte: 5 + 3 = = =
        arrumar();
        QStringList l = semPonta(m_p);
        for (int n = abertos(l); n > 0; --n) l << QStringLiteral(")");
        if (!temConta(l)) { m_p = l; return; }
        const auto r = resolver(l);
        m_feita = texto(l);
        if (!r.first) { m_antes = m_p; m_erro = r.second; return; }
        m_repete.clear(); const int i = inicio(l); if (i > 0 && ehSinal(l[i - 1]) && i - 1 > 0) m_repete = l.mid(i - 1);
        m_valor = *r.first; m_resultado = mostrar(m_valor, l); m_pronta = true; m_p = l;
        ContasFeitas::guardar(m_feita, m_resultado, m_valor); reler();
    }
    void reler() { const auto n = ContasFeitas::ler(); if (n != m_contas) { m_contas = n; Q_EMIT contasMudaram(); } }

    QStringList m_p, m_antes, m_repete;
    QString m_erro, m_feita, m_resultado;
    double m_valor = 0; bool m_pronta = false, m_rad = false, m_exp = false;
    KConfigGroup m_cfg; QVariantList m_contas; QFileSystemWatcher m_vigia; QTimer m_espera;
};
