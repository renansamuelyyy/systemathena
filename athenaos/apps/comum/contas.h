#pragma once
// Respostas prontas da Busca: contas ("25% de 480"), conversões ("10 km em milhas", "12 dólares em reais") e datas
// ("que dia cai 13 de março", "quantos dias faltam para o natal"). Tudo feito aqui; só a cotação do dinheiro vem de
// fora (Banco Central Europeu, uma vez a cada 12 horas, e só quando alguém pergunta).
#include <QDate>
#include <QDateTime>
#include <QHash>
#include <QLocale>
#include <QRegularExpression>
#include <QString>
#include <QStringList>
#include <QTimeZone>
#include <cmath>
#include <optional>

namespace Contas
{
struct Resposta {
    QString titulo;     // "120"
    QString sub;        // "25% de 480"
    QString copia;      // o que vai para a área de transferência
    QString tipo;       // conta | conversao | data | hora
    explicit operator bool() const { return !titulo.isEmpty(); }
};

inline QString semAcento(const QString &t)
{
    QString r;
    for (const QChar c : t.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) r += c;
    return r.toLower();
}
inline QLocale br() { return QLocale(QLocale::Portuguese, QLocale::Brazil); }

// número para mostrar: até 10 algarismos que contam, sem zeros sobrando, milhar com ponto
inline QString numero(double v, int casas = -1)
{
    if (!std::isfinite(v)) return {};
    if (v == 0) return QStringLiteral("0");
    const double a = std::fabs(v);
    if (a >= 1e15 || a < 1e-9) return br().toString(v, 'g', 8);
    if (casas < 0) casas = qBound(0, 9 - int(std::floor(std::log10(a))), 10);
    QString s = br().toString(v, 'f', casas);
    if (casas > 0 && s.contains(QLatin1Char(','))) {
        while (s.endsWith(QLatin1Char('0'))) s.chop(1);
        if (s.endsWith(QLatin1Char(','))) s.chop(1);
    }
    return s == QLatin1String("-0") ? QStringLiteral("0") : s;
}

// "1.234,56", "1234.56", "1,5", "1.500" (milhar) → número
inline std::optional<double> lerNumero(QString s)
{
    s.remove(QLatin1Char(' '));
    const int v = s.count(QLatin1Char(',')), p = s.count(QLatin1Char('.'));
    if (v == 1 && p >= 1 && s.lastIndexOf(QLatin1Char(',')) > s.lastIndexOf(QLatin1Char('.'))) { s.remove(QLatin1Char('.')); s.replace(QLatin1Char(','), QLatin1Char('.')); }
    else if (v == 1 && p == 0) s.replace(QLatin1Char(','), QLatin1Char('.'));
    else if (v >= 1 && p == 1) s.remove(QLatin1Char(','));
    else if (v == 0 && p >= 1) {
        static const QRegularExpression milhar(QStringLiteral("^\\d{1,3}(\\.\\d{3})+$"));
        if (milhar.match(s).hasMatch()) s.remove(QLatin1Char('.'));
    }
    bool ok; const double d = s.toDouble(&ok);
    return ok ? std::optional<double>(d) : std::nullopt;
}

// ── contas ──
class Leitor
{
public:
    explicit Leitor(const QString &t) : s(t) {}
    std::optional<double> tudo()
    {
        const double v = soma();
        pula();
        if (erro || i < s.size() || !std::isfinite(v)) return std::nullopt;
        return v;
    }
    int contas = 0;      // quantas operações: "480" sozinho não é uma conta
    double grau = M_PI / 180;      // 1 = os ângulos já estão em radianos (a Calculadora deixa escolher)
    enum Motivo { Nenhum, Zero, Dominio };
    Motivo motivo = Nenhum;        // por que não deu: divisão por zero, raiz de número negativo…
private:
    void pula() { while (i < s.size() && s[i].isSpace()) ++i; }
    bool come(const QString &t) { pula(); if (QStringView(s).mid(i).startsWith(t)) { i += t.size(); return true; } return false; }
    QChar olha() { pula(); return i < s.size() ? s[i] : QChar(); }
    double soma()
    {
        double a = produto();
        for (;;) {
            const QChar c = olha();
            if (c != QLatin1Char('+') && c != QLatin1Char('-')) return a;
            ++i; ++contas; pct = false;
            double b = produto();
            if (pct) { b = a * b; pct = false; }     // 200 + 10% = 220
            a = c == QLatin1Char('+') ? a + b : a - b;
        }
    }
    double produto()
    {
        double a = potencia();
        for (;;) {
            const QChar c = olha();
            if (c == QLatin1Char('*') || c == QLatin1Char('/')) { ++i; ++contas; const double b = potencia(); pct = false; if (c == QLatin1Char('/') && b == 0 && !erro) motivo = Zero; a = c == QLatin1Char('*') ? a * b : a / b; }
            else if (c == QLatin1Char('(') || c.isLetter()) { const bool resto = QStringView(s).mid(i).startsWith(QLatin1String("mod")); if (resto) { i += 3; ++contas; a = std::fmod(a, potencia()); } else { ++contas; a *= potencia(); } }
            else return a;
            if (erro) return 0;
        }
    }
    double potencia()
    {
        if (olha() == QLatin1Char('-')) { ++i; return -potencia(); }
        if (olha() == QLatin1Char('+')) { ++i; return potencia(); }
        double a = depois(atomo());
        if (olha() == QLatin1Char('^')) { ++i; ++contas; a = std::pow(a, potencia()); }
        return a;
    }
    double depois(double a)
    {
        for (;;) {
            const QChar c = olha();
            if (c == QLatin1Char('%')) { ++i; ++contas; a /= 100; pct = true; }
            else if (c == QLatin1Char('!')) { ++i; ++contas; if (a < 0 || a > 170 || a != std::floor(a)) { if (a <= 170) motivo = Dominio; erro = true; return 0; } a = std::tgamma(a + 1); a = std::round(a); }
            else if (c == QChar(0x00B2)) { ++i; ++contas; a *= a; }
            else if (c == QChar(0x00B3)) { ++i; ++contas; a = a * a * a; }
            else return a;
        }
    }
    double atomo()
    {
        const QChar c = olha();
        if (c == QLatin1Char('(')) { ++i; const double v = soma(); pct = false; if (!come(QStringLiteral(")"))) { if (i < s.size()) erro = true; } return v; }
        if (c == QChar(0x221A)) { ++i; ++contas; const double x = atomo(); if (x < 0) motivo = Dominio; return std::sqrt(x); }
        if (c.isDigit() || c == QLatin1Char('.') || c == QLatin1Char(',')) {
            int j = i; while (j < s.size() && (s[j].isDigit() || s[j] == QLatin1Char('.') || s[j] == QLatin1Char(','))) ++j;
            const auto v = lerNumero(s.mid(i, j - i)); i = j;
            if (!v) { erro = true; return 0; }
            return *v;
        }
        if (c.isLetter()) {
            int j = i; while (j < s.size() && s[j].isLetter()) ++j;
            const QString n = s.mid(i, j - i); i = j;
            if (n == QLatin1String("pi") || n == QStringLiteral("π")) { ++contas; return M_PI; }
            if (n == QLatin1String("e")) { ++contas; return M_E; }
            static const QHash<QString, double (*)(double)> f{
                {QStringLiteral("raiz"), [](double x) { return std::sqrt(x); }}, {QStringLiteral("sqrt"), [](double x) { return std::sqrt(x); }}, {QStringLiteral("cubica"), [](double x) { return std::cbrt(x); }},
                {QStringLiteral("sen"), [](double x) { return std::sin(x); }}, {QStringLiteral("sin"), [](double x) { return std::sin(x); }},
                {QStringLiteral("cos"), [](double x) { return std::cos(x); }}, {QStringLiteral("tan"), [](double x) { return std::tan(x); }}, {QStringLiteral("tg"), [](double x) { return std::tan(x); }},
                {QStringLiteral("log"), [](double x) { return std::log10(x); }}, {QStringLiteral("ln"), [](double x) { return std::log(x); }}, {QStringLiteral("abs"), [](double x) { return std::fabs(x); }}};
            const auto it = f.constFind(n);
            if (it != f.cend()) {
                ++contas;
                const bool angulo = n[0] == QLatin1Char('s') ? n[1] != QLatin1Char('q') : n == QLatin1String("cos") || n[0] == QLatin1Char('t');
                // "sen 30²" é o seno de 900; em "sen(30)²" o quadrado é do resultado
                double x = olha() == QLatin1Char('(') ? atomo() : depois(atomo());
                if (angulo) x *= grau;
                if ((n[0] == QLatin1Char('t') && std::fabs(std::cos(x)) < 1e-14) || (n[0] == QLatin1Char('l') && x <= 0) || ((n == QLatin1String("raiz") || n == QLatin1String("sqrt")) && x < 0)) { motivo = Dominio; erro = true; return 0; }
                const double v = (*it)(x);
                return std::fabs(v) < 1e-14 && angulo ? 0 : v;
            }
        }
        erro = true;
        return 0;
    }
    QString s; int i = 0; bool erro = false, pct = false;
};

inline Resposta conta(const QString &pergunta)
{
    QString t = semAcento(pergunta).trimmed();
    static const QRegularExpression inicio(QStringLiteral("^(quanto (e|da|sao|fica)|calcul(e|a|ar)|=)\\s*"));
    t.remove(inicio);
    while (t.endsWith(QLatin1Char('?')) || t.endsWith(QLatin1Char('='))) t = t.chopped(1).trimmed();
    if (t.isEmpty()) return {};
    const QString mostrada = t;
    // palavras → sinais
    static const QList<QPair<QRegularExpression, QString>> troca{
        {QRegularExpression(QStringLiteral("(\\d)\\s*%\\s*(de|do|da|of)\\s+")), QStringLiteral("\\1% * ")}, {QRegularExpression(QStringLiteral("\\bpor cento( de| do| da)?\\b")), QStringLiteral("% *")},
        {QRegularExpression(QStringLiteral("\\braiz cubica (de )?")), QStringLiteral("cubica ")}, {QRegularExpression(QStringLiteral("\\braiz (quadrada )?(de )?")), QStringLiteral("raiz ")},
        {QRegularExpression(QStringLiteral("\\bao quadrado\\b")), QStringLiteral("^2")}, {QRegularExpression(QStringLiteral("\\bao cubo\\b")), QStringLiteral("^3")},
        {QRegularExpression(QStringLiteral("\\b(elevado a|elevado ao|\\*\\*)\\b")), QStringLiteral("^")}, {QRegularExpression(QStringLiteral("\\bmais\\b")), QStringLiteral("+")},
        {QRegularExpression(QStringLiteral("\\bmenos\\b")), QStringLiteral("-")}, {QRegularExpression(QStringLiteral("\\b(vezes|multiplicado por)\\b")), QStringLiteral("*")},
        {QRegularExpression(QStringLiteral("\\b(dividido por|dividido|sobre)\\b")), QStringLiteral("/")}, {QRegularExpression(QStringLiteral("(?<=[\\d\\s)])x(?=[\\d\\s(])")), QStringLiteral("*")},
        {QRegularExpression(QStringLiteral("(\\d) *:(?= *\\d)")), QStringLiteral("\\1/")}};
    for (const auto &[de, para] : troca) t.replace(de, para);
    t.replace(QStringLiteral("% *").append(QLatin1Char('$')), QStringLiteral("%"));
    t.replace(QChar(0x00D7), QLatin1Char('*')).replace(QChar(0x00F7), QLatin1Char('/')).replace(QChar(0x2212), QLatin1Char('-')).replace(QStringLiteral("**"), QStringLiteral("^"));
    t = t.trimmed(); if (t.endsWith(QLatin1String("% *"))) t.chop(2);
    if (!t.contains(QRegularExpression(QStringLiteral("[\\d\\x{221A}]|\\bpi\\b")))) return {};
    Leitor l(t);
    const auto v = l.tudo();
    if (!v || l.contas == 0) return {};
    const QString r = numero(*v);
    return {r, pergunta.trimmed(), QString(r).remove(QLatin1Char('.')), QStringLiteral("conta")};
}

// ── conversões ──
struct Unidade { const char *nomes; const char *mostra; const char *mostra1; char grupo; double fator; double soma; };   // valor × fator + soma = unidade base
inline const QList<Unidade> &unidades()
{
    // grupos: c comprimento (m) · m massa (kg) · t temperatura (K) · v volume (L) · a área (m²) · s tempo (s) · h velocidade (m/s) · d dados (byte) · e energia (J) · p pressão (Pa) · w potência (W) · g ângulo (°)
    static const QList<Unidade> u{
        {"km|quilometro|quilometros|kilometros", "quilômetros", "quilômetro", 'c', 1000, 0}, {"m|metro|metros", "metros", "metro", 'c', 1, 0}, {"cm|centimetro|centimetros", "centímetros", "centímetro", 'c', .01, 0},
        {"mm|milimetro|milimetros", "milímetros", "milímetro", 'c', .001, 0}, {"mi|milha|milhas|miles", "milhas", "milha", 'c', 1609.344, 0}, {"ft|pe|pes", "pés", "pé", 'c', .3048, 0},
        {"in|pol|polegada|polegadas|\"", "polegadas", "polegada", 'c', .0254, 0}, {"yd|jarda|jardas", "jardas", "jarda", 'c', .9144, 0}, {"nmi|milhas nauticas|milha nautica", "milhas náuticas", "milha náutica", 'c', 1852, 0},
        {"anos-luz|ano-luz|anos luz|ano luz", "anos-luz", "ano-luz", 'c', 9.4607304725808e15, 0}, {"leguas|legua", "léguas", "légua", 'c', 6600, 0}, {"micrometros|micrometro|um", "micrômetros", "micrômetro", 'c', 1e-6, 0},
        {"kg|quilo|quilos|quilograma|quilogramas|kilo|kilos", "quilos", "quilo", 'm', 1, 0}, {"g|grama|gramas", "gramas", "grama", 'm', .001, 0}, {"mg|miligrama|miligramas", "miligramas", "miligrama", 'm', 1e-6, 0},
        {"t|ton|tonelada|toneladas", "toneladas", "tonelada", 'm', 1000, 0}, {"lb|lbs|libra|libras", "libras", "libra", 'm', .45359237, 0}, {"oz|onca|oncas", "onças", "onça", 'm', .028349523125, 0}, {"@|arroba|arrobas", "arrobas", "arroba", 'm', 15, 0},
        {"c|\u00b0c|grau celsius|graus celsius|celsius|graus|grau", "°C", "°C", 't', 1, 273.15}, {"f|\u00b0f|fahrenheit|graus fahrenheit|grau fahrenheit", "°F", "°F", 't', 5. / 9, 459.67 * 5 / 9}, {"k|kelvin|kelvins", "K", "K", 't', 1, 0},
        {"l|litro|litros", "litros", "litro", 'v', 1, 0}, {"ml|mililitro|mililitros", "mililitros", "mililitro", 'v', .001, 0}, {"m3|m\u00b3|metro cubico|metros cubicos", "metros cúbicos", "metro cúbico", 'v', 1000, 0},
        {"gal|galao|galoes", "galões", "galão", 'v', 3.785411784, 0}, {"xicara|xicaras", "xícaras", "xícara", 'v', .24, 0}, {"colher de sopa|colheres de sopa", "colheres de sopa", "colher de sopa", 'v', .015, 0},
        {"colher de cha|colheres de cha", "colheres de chá", "colher de chá", 'v', .005, 0}, {"fl oz|onca fluida|oncas fluidas", "onças fluidas", "onça fluida", 'v', .0295735295625, 0}, {"copo|copos", "copos", "copo", 'v', .2, 0},
        {"m2|m\u00b2|metro quadrado|metros quadrados", "metros quadrados", "metro quadrado", 'a', 1, 0}, {"km2|km\u00b2|quilometro quadrado|quilometros quadrados", "quilômetros quadrados", "quilômetro quadrado", 'a', 1e6, 0},
        {"ha|hectare|hectares", "hectares", "hectare", 'a', 1e4, 0}, {"acre|acres", "acres", "acre", 'a', 4046.8564224, 0}, {"alqueire|alqueires|alqueire paulista|alqueires paulistas", "alqueires paulistas", "alqueire paulista", 'a', 24200, 0}, {"alqueire mineiro|alqueires mineiros", "alqueires mineiros", "alqueire mineiro", 'a', 48400, 0},
        {"ft2|pe quadrado|pes quadrados", "pés quadrados", "pé quadrado", 'a', .09290304, 0},
        {"s|seg|segundo|segundos", "segundos", "segundo", 's', 1, 0}, {"min|minuto|minutos", "minutos", "minuto", 's', 60, 0}, {"h|hora|horas", "horas", "hora", 's', 3600, 0}, {"dia|dias", "dias", "dia", 's', 86400, 0},
        {"semana|semanas", "semanas", "semana", 's', 604800, 0}, {"mes|meses", "meses", "mês", 's', 2629746, 0}, {"ano|anos", "anos", "ano", 's', 31556952, 0}, {"ms|milissegundo|milissegundos", "milissegundos", "milissegundo", 's', .001, 0},
        {"km/h|kmh|kph|quilometros por hora|quilometro por hora", "km/h", "km/h", 'h', 1 / 3.6, 0}, {"m/s|metros por segundo|metro por segundo", "m/s", "m/s", 'h', 1, 0}, {"mph|milhas por hora|milha por hora", "milhas por hora", "milha por hora", 'h', .44704, 0}, {"nos|no|knots", "nós", "nó", 'h', 1852. / 3600, 0},
        {"b|byte|bytes", "bytes", "byte", 'd', 1, 0}, {"kb|quilobyte|quilobytes", "KB", "KB", 'd', 1e3, 0}, {"mb|megabyte|megabytes|mega|megas", "MB", "MB", 'd', 1e6, 0}, {"gb|gigabyte|gigabytes|giga|gigas", "GB", "GB", 'd', 1e9, 0},
        {"tb|terabyte|terabytes|tera|teras", "TB", "TB", 'd', 1e12, 0}, {"kib", "KiB", "KiB", 'd', 1024, 0}, {"mib", "MiB", "MiB", 'd', 1048576, 0}, {"gib", "GiB", "GiB", 'd', 1073741824, 0}, {"tib", "TiB", "TiB", 'd', 1099511627776., 0}, {"mbit|megabit|megabits", "megabits", "megabit", 'd', 125000, 0}, {"gbit|gigabit|gigabits", "gigabits", "gigabit", 'd', 125000000, 0},
        {"j|joule|joules", "joules", "joule", 'e', 1, 0}, {"cal|caloria|calorias", "calorias", "caloria", 'e', 4.184, 0}, {"kcal|quilocaloria|quilocalorias", "kcal", "kcal", 'e', 4184, 0}, {"kwh|quilowatt-hora|quilowatts-hora", "kWh", "kWh", 'e', 3.6e6, 0}, {"kj|quilojoules", "kJ", "kJ", 'e', 1000, 0}, {"btu|btus", "BTU", "BTU", 'e', 1055.05585262, 0},
        {"pa|pascal|pascais", "pascais", "pascal", 'p', 1, 0}, {"bar|bares", "bar", "bar", 'p', 1e5, 0}, {"psi", "psi", "psi", 'p', 6894.757293168, 0}, {"atm|atmosfera|atmosferas", "atmosferas", "atmosfera", 'p', 101325, 0}, {"mmhg", "mmHg", "mmHg", 'p', 133.322387415, 0},
        {"w|watt|watts", "watts", "watt", 'w', 1, 0}, {"kw|quilowatt|quilowatts", "kW", "kW", 'w', 1000, 0}, {"cv|cavalo|cavalos", "cv", "cv", 'w', 735.49875, 0}, {"hp", "hp", "hp", 'w', 745.69987158227, 0},
    };
    return u;
}
// a unidade de sempre para mostrar quando a pessoa não diz para qual ("10 milhas" → quilômetros)
inline QString padraoDe(const Unidade &u)
{
    const QString n = QString::fromUtf8(u.nomes).section(QLatin1Char('|'), 0, 0);
    static const QHash<QString, QString> p{{"km", "mi"}, {"m", "pe"}, {"cm", "pol"}, {"mm", "pol"}, {"mi", "km"}, {"ft", "m"}, {"in", "cm"}, {"yd", "m"}, {"nmi", "km"}, {"anos-luz", "km"}, {"leguas", "km"}, {"kg", "lb"}, {"g", "oz"}, {"t", "kg"}, {"lb", "kg"}, {"oz", "g"}, {"@", "kg"},
        {"f", "c"}, {"k", "c"}, {"c", "f"}, {"l", "gal"}, {"gal", "l"}, {"xicara", "ml"}, {"colher de sopa", "ml"}, {"colher de cha", "ml"}, {"fl oz", "ml"}, {"copo", "ml"}, {"ha", "m2"}, {"acre", "m2"}, {"alqueire", "ha"}, {"alqueire mineiro", "ha"}, {"km2", "ha"}, {"mph", "km/h"}, {"nos", "km/h"}, {"km/h", "mph"}, {"m/s", "km/h"}, {"psi", "bar"}, {"cv", "kw"}, {"hp", "cv"}, {"kcal", "kj"}, {"kwh", "kj"}};
    return p.value(n);
}
inline const Unidade *acharUnidade(const QString &nome)
{
    const QString n = semAcento(nome).trimmed();
    for (const Unidade &u : unidades())
        if (QString::fromUtf8(u.nomes).split(QLatin1Char('|')).contains(n)) return &u;
    return nullptr;
}

// dinheiro: nome → código (as taxas são por 1 euro)
inline QString moeda(const QString &nome)
{
    static const QHash<QString, QString> m{{"real", "BRL"}, {"reais", "BRL"}, {"brl", "BRL"}, {"r$", "BRL"}, {"dolar", "USD"}, {"dolares", "USD"}, {"usd", "USD"}, {"us$", "USD"}, {"$", "USD"}, {"dolar americano", "USD"}, {"dolares americanos", "USD"}, {"euro", "EUR"}, {"euros", "EUR"}, {"eur", "EUR"}, {QString::fromUtf8("€"), "EUR"},
        {"libra esterlina", "GBP"}, {"libras esterlinas", "GBP"}, {"gbp", "GBP"}, {QString::fromUtf8("£"), "GBP"}, {"iene", "JPY"}, {"ienes", "JPY"}, {"jpy", "JPY"}, {"yuan", "CNY"}, {"yuans", "CNY"}, {"cny", "CNY"}, {"franco suico", "CHF"}, {"francos suicos", "CHF"}, {"chf", "CHF"},
        {"dolar canadense", "CAD"}, {"dolares canadenses", "CAD"}, {"cad", "CAD"}, {"dolar australiano", "AUD"}, {"dolares australianos", "AUD"}, {"aud", "AUD"}, {"peso mexicano", "MXN"}, {"pesos mexicanos", "MXN"}, {"mxn", "MXN"}, {"won", "KRW"}, {"wons", "KRW"}, {"krw", "KRW"}, {"rupia", "INR"}, {"rupias", "INR"}, {"inr", "INR"}, {"rand", "ZAR"}, {"rands", "ZAR"}, {"zar", "ZAR"}, {"lira turca", "TRY"}, {"liras turcas", "TRY"}, {"coroa sueca", "SEK"}, {"coroas suecas", "SEK"}};
    return m.value(semAcento(nome).trimmed());
}
inline QString nomeMoeda(const QString &cod, double v)
{
    static const QHash<QString, QPair<QString, QString>> n{{"BRL", {"real", "reais"}}, {"USD", {"dólar", "dólares"}}, {"EUR", {"euro", "euros"}}, {"GBP", {"libra esterlina", "libras esterlinas"}}, {"JPY", {"iene", "ienes"}}, {"CNY", {"yuan", "yuans"}}, {"CHF", {"franco suíço", "francos suíços"}}, {"CAD", {"dólar canadense", "dólares canadenses"}},
        {"AUD", {"dólar australiano", "dólares australianos"}}, {"MXN", {"peso mexicano", "pesos mexicanos"}}, {"KRW", {"won", "wons"}}, {"INR", {"rupia", "rupias"}}, {"ZAR", {"rand", "rands"}}, {"TRY", {"lira turca", "liras turcas"}}, {"SEK", {"coroa sueca", "coroas suecas"}}};
    const auto p = n.value(cod, {cod, cod});
    return std::fabs(v) == 1 ? p.first : p.second;
}
struct Pedido { double valor = 0; QString de, para; bool dinheiro = false; };
inline std::optional<Pedido> pedidoDeConversao(const QString &pergunta)
{
    QString t = semAcento(pergunta).trimmed();
    static const QRegularExpression ini(QStringLiteral("^(converter|converta|quanto (e|sao|vale|valem|da)|quantos? )\\s*"));
    t.remove(ini);
    while (t.endsWith(QLatin1Char('?'))) t = t.chopped(1).trimmed();
    static const QRegularExpression simbolo(QStringLiteral("^(r\\$|us\\$|\\$|\u20ac|\u00a3)\\s*([\\d.,]+)"));
    t.replace(simbolo, QStringLiteral("\\2 \\1"));
    static const QRegularExpression f(QStringLiteral("^(-?[\\d.,]+|um|uma)\\s*([a-z\u00b0@\"$\u20ac\u00a3\u00b2\u00b3/][a-z0-9\u00b0@\"$\u20ac\u00a3\u00b2\u00b3/ -]*?)(?:\\s+(?:em|para|pra|in|to|->|=)\\s+([a-z\u00b0@\"$\u20ac\u00a3\u00b2\u00b3/][a-z0-9\u00b0@\"$\u20ac\u00a3\u00b2\u00b3/ -]*))?$"));
    const auto m = f.match(t);
    if (!m.hasMatch()) return std::nullopt;
    Pedido p;
    if (m.captured(1).startsWith(QLatin1String("um"))) p.valor = 1;
    else { const auto v = lerNumero(m.captured(1)); if (!v) return std::nullopt; p.valor = *v; }
    p.de = m.captured(2).trimmed(); p.para = m.captured(3).trimmed();
    const QString md = moeda(p.de), mp = moeda(p.para);
    if (!md.isEmpty() && (p.para.isEmpty() || !mp.isEmpty())) { p.dinheiro = true; p.de = md; p.para = mp.isEmpty() ? (md == QLatin1String("BRL") ? QStringLiteral("USD") : QStringLiteral("BRL")) : mp; if (p.de == p.para) return std::nullopt; return p; }
    // "libra" sozinha é peso; "20 libras em reais" é dinheiro
    if (!mp.isEmpty() && (p.de == QLatin1String("libra") || p.de == QLatin1String("libras"))) { p.dinheiro = true; p.de = QStringLiteral("GBP"); p.para = mp; return p; }
    return p;
}
inline Resposta conversao(const QString &pergunta)
{
    const auto p = pedidoDeConversao(pergunta);
    if (!p || p->dinheiro) return {};
    const Unidade *a = acharUnidade(p->de);
    if (!a) return {};
    const Unidade *b = acharUnidade(p->para.isEmpty() ? padraoDe(*a) : p->para);
    if (!b || a->grupo != b->grupo || a == b) return {};
    const double v = (p->valor * a->fator + a->soma - b->soma) / b->fator;
    const auto nome = [](const Unidade *u, double x) { return QString::fromUtf8(std::fabs(x) == 1 ? u->mostra1 : u->mostra); };
    const auto dois = [](double x) { const double y = std::fabs(x); return numero(x, y >= 100 ? 2 : y >= 1 ? 3 : -1); };
    const QString r = dois(v);
    return {r + QLatin1Char(' ') + nome(b, v), numero(p->valor) + QLatin1Char(' ') + nome(a, p->valor), QString(r).remove(QLatin1Char('.')), QStringLiteral("conversao")};
}
// taxas: código → quanto vale 1 euro
inline Resposta cambio(const Pedido &p, const QHash<QString, double> &taxas, const QDate &dia)
{
    const double a = p.de == QLatin1String("EUR") ? 1 : taxas.value(p.de), b = p.para == QLatin1String("EUR") ? 1 : taxas.value(p.para);
    if (a <= 0 || b <= 0) return {};
    const double v = p.valor / a * b;
    const QString r = br().toString(v, 'f', 2);
    return {(p.para == QLatin1String("BRL") ? QStringLiteral("R$ ") + r : r + QLatin1Char(' ') + nomeMoeda(p.para, v)),
            QStringLiteral("%1 %2, cotação de %3 (Banco Central Europeu)").arg(numero(p.valor), nomeMoeda(p.de, p.valor), br().toString(dia, QStringLiteral("d 'de' MMMM"))),
            QString(r).remove(QLatin1Char('.')), QStringLiteral("conversao")};
}

// ── datas e horas ──
inline std::optional<QDate> lerData(QString t, const QDate &hoje, bool proxima = true)
{
    t = semAcento(t).trimmed();
    static const QRegularExpression artigo(QStringLiteral("^(o |a |dia |no dia |em )+"));
    t.remove(artigo);
    const auto seguinte = [&](int m, int d) { QDate x(hoje.year(), m, d); if (!x.isValid() || (proxima && x < hoje)) x = QDate(hoje.year() + 1, m, d); while (!x.isValid() && x.year() == 0) x = QDate(hoje.year() + 2, m, d); return x; };
    if (t == QLatin1String("hoje")) return hoje;
    if (t == QLatin1String("amanha")) return hoje.addDays(1);
    if (t == QLatin1String("depois de amanha")) return hoje.addDays(2);
    if (t == QLatin1String("ontem")) return hoje.addDays(-1);
    // Páscoa (Meeus) e as datas que saem dela
    const auto pascoa = [](int a) { const int b = a % 19, c = a / 100, d = a % 100, e = c / 4, f = c % 4, g = (8 * c + 13) / 25, h = (19 * b + c - e - g + 15) % 30, i = d / 4, k = d % 4, l = (32 + 2 * f + 2 * i - h - k) % 7, m = (b + 11 * h + 22 * l) / 451; const int x = h + l - 7 * m + 114; return QDate(a, x / 31, x % 31 + 1); };
    const auto movel = [&](int dias) { QDate x = pascoa(hoje.year()).addDays(dias); return x < hoje ? pascoa(hoje.year() + 1).addDays(dias) : x; };
    const auto domingo = [&](int mes, int n) { auto f = [&](int a) { QDate x(a, mes, 1); return x.addDays((7 - x.dayOfWeek()) % 7 + 7 * (n - 1)); }; const QDate x = f(hoje.year()); return x < hoje ? f(hoje.year() + 1) : x; };
    QString s = t; QDate fixa; const int ano = [&] { static const QRegularExpression a(QStringLiteral("(?: de| /)? (\\d{4})$")); const auto m = a.match(s); if (!m.hasMatch()) return 0; s = s.left(m.capturedStart()).trimmed(); return m.captured(1).toInt(); }();
    if (s == QLatin1String("natal")) fixa = seguinte(12, 25);
    else if (s == QLatin1String("vespera de natal")) fixa = seguinte(12, 24);
    else if (s == QLatin1String("ano novo") || s == QLatin1String("reveillon")) fixa = seguinte(1, 1);
    else if (s == QLatin1String("dia dos namorados") || s == QLatin1String("dos namorados") || s == QLatin1String("namorados")) fixa = seguinte(6, 12);
    else if (s == QLatin1String("dia das criancas") || s == QLatin1String("das criancas")) fixa = seguinte(10, 12);
    else if (s == QLatin1String("independencia")) fixa = seguinte(9, 7);
    else if (s == QLatin1String("sao joao")) fixa = seguinte(6, 24);
    else if (s == QLatin1String("pascoa")) fixa = ano ? pascoa(ano) : movel(0);
    else if (s == QLatin1String("carnaval")) fixa = ano ? pascoa(ano).addDays(-47) : movel(-47);
    else if (s == QLatin1String("sexta-feira santa") || s == QLatin1String("sexta feira santa")) fixa = ano ? pascoa(ano).addDays(-2) : movel(-2);
    else if (s == QLatin1String("corpus christi")) fixa = ano ? pascoa(ano).addDays(60) : movel(60);
    else if (s == QLatin1String("dia das maes") || s == QLatin1String("das maes")) fixa = domingo(5, 2);
    else if (s == QLatin1String("dia dos pais") || s == QLatin1String("dos pais")) fixa = domingo(8, 2);
    if (fixa.isValid()) { if (ano && fixa.year() != ano) { const QDate x(ano, fixa.month(), fixa.day()); return x; } return fixa; }
    static const QStringList meses{"janeiro", "fevereiro", "marco", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"};
    static const QRegularExpression porExtenso(QStringLiteral("^(\\d{1,2}|primeiro|1o)(?:o)? (?:de )?([a-z]{3,9})(?:(?: de)? (\\d{4}))?$")), barras(QStringLiteral("^(\\d{1,2})[/.-](\\d{1,2})(?:[/.-](\\d{2}|\\d{4}))?$"));
    if (const auto m = porExtenso.match(t); m.hasMatch()) {
        int mes = 0; for (int i = 0; i < 12; ++i) if (meses[i] == m.captured(2) || (m.captured(2).size() == 3 && meses[i].startsWith(m.captured(2)))) mes = i + 1;
        if (!mes) return std::nullopt;
        const int d = m.captured(1).at(0).isDigit() ? m.captured(1).left(2).remove(QLatin1Char('o')).toInt() : 1;
        const QDate x = m.captured(3).isEmpty() ? seguinte(mes, d) : QDate(m.captured(3).toInt(), mes, d);
        return x.isValid() ? std::optional<QDate>(x) : std::nullopt;
    }
    if (const auto m = barras.match(t); m.hasMatch()) {
        int a = m.captured(3).toInt(); if (!m.captured(3).isEmpty() && a < 100) a += 2000;
        const QDate x = m.captured(3).isEmpty() ? seguinte(m.captured(2).toInt(), m.captured(1).toInt()) : QDate(a, m.captured(2).toInt(), m.captured(1).toInt());
        return x.isValid() ? std::optional<QDate>(x) : std::nullopt;
    }
    return std::nullopt;
}
inline QString maiuscula(QString s) { if (!s.isEmpty()) s[0] = s[0].toUpper(); return s; }
inline QString distancia(const QDate &hoje, const QDate &d)
{
    const qint64 n = hoje.daysTo(d);
    if (n == 0) return QStringLiteral("É hoje");
    if (n == 1) return QStringLiteral("É amanhã");
    if (n == -1) return QStringLiteral("Foi ontem");
    return n > 0 ? QStringLiteral("Faltam %1 dias").arg(br().toString(n)) : QStringLiteral("Foi há %1 dias").arg(br().toString(-n));
}
inline QString porExtenso(const QDate &d) { return maiuscula(br().toString(d, QStringLiteral("dddd, d 'de' MMMM 'de' yyyy"))); }
inline Resposta data(const QString &pergunta, const QDateTime &agora)
{
    QString t = semAcento(pergunta).trimmed();
    while (t.endsWith(QLatin1Char('?'))) t = t.chopped(1).trimmed();
    const QDate hoje = agora.date();
    const auto resp = [&](const QDate &d) { return Resposta{porExtenso(d), distancia(hoje, d), br().toString(d, QStringLiteral("dd/MM/yyyy")), QStringLiteral("data")}; };
    static const QRegularExpression queDia(QStringLiteral("^(?:em )?(?:que|qual) dia (?:da semana )?(?:cai|e|vai cair|sera|foi|caiu)(?: o| a)? (.+)$")), quando(QStringLiteral("^quando (?:e|cai|sera|vai ser)(?: o| a)? (.+)$")),
        faltam(QStringLiteral("^(?:quantos? dias? )?(?:falta|faltam)(?: quantos dias?)? (?:para|pra|ate|pro)(?: o| a)? (.+)$")), quantos(QStringLiteral("^quantos dias (?:para|pra|ate|pro)(?: o| a)? (.+)$")),
        daqui(QStringLiteral("^(?:que dia (?:e|sera|vai ser|cai) )?daqui (?:a )?(\\d+|um|uma|dois|duas|tres) (dias?|semanas?|mes|meses|anos?)$")), ha(QStringLiteral("^(?:que dia (?:foi|era) )?ha (\\d+) (dias?|semanas?|mes|meses|anos?)(?: atras)?$")),
        entre(QStringLiteral("^(?:quantos )?dias entre (.+) e (.+)$")), hora(QStringLiteral("^(?:que horas? (?:sao|e)|horas?|hora certa)(?: (?:em|no|na|nos|nas|de|do|da) (.+))?$"));
    if (t == QLatin1String("que dia e hoje") || t == QLatin1String("data de hoje") || t == QLatin1String("hoje")) return {porExtenso(hoje), QStringLiteral("Semana %1 do ano").arg(hoje.weekNumber()), br().toString(hoje, QStringLiteral("dd/MM/yyyy")), QStringLiteral("data")};
    if (const auto m = daqui.match(t); m.hasMatch()) {
        static const QHash<QString, int> n{{"um", 1}, {"uma", 1}, {"dois", 2}, {"duas", 2}, {"tres", 3}};
        const int q = n.contains(m.captured(1)) ? n.value(m.captured(1)) : m.captured(1).toInt(); const QString u = m.captured(2);
        const QDate d = u.startsWith(QLatin1String("dia")) ? hoje.addDays(q) : u.startsWith(QLatin1String("sem")) ? hoje.addDays(7LL * q) : u.startsWith(QLatin1String("me")) ? hoje.addMonths(q) : hoje.addYears(q);
        return resp(d);
    }
    if (const auto m = ha.match(t); m.hasMatch()) {
        const int q = -m.captured(1).toInt(); const QString u = m.captured(2);
        return resp(u.startsWith(QLatin1String("dia")) ? hoje.addDays(q) : u.startsWith(QLatin1String("sem")) ? hoje.addDays(7LL * q) : u.startsWith(QLatin1String("me")) ? hoje.addMonths(q) : hoje.addYears(q));
    }
    if (const auto m = entre.match(t); m.hasMatch()) {
        const auto a = lerData(m.captured(1), hoje, false), b = lerData(m.captured(2), hoje, false);
        if (a && b) return {QStringLiteral("%1 dias").arg(br().toString(std::llabs(a->daysTo(*b)))), QStringLiteral("De %1 a %2").arg(br().toString(*a, QStringLiteral("d 'de' MMMM")), br().toString(*b, QStringLiteral("d 'de' MMMM 'de' yyyy"))), QString::number(std::llabs(a->daysTo(*b))), QStringLiteral("data")};
    }
    for (const auto &r : {quantos, faltam}) if (const auto m = r.match(t); m.hasMatch()) if (const auto d = lerData(m.captured(1), hoje)) return {distancia(hoje, *d), porExtenso(*d), QString::number(hoje.daysTo(*d)), QStringLiteral("data")};
    for (const auto &r : {queDia, quando}) if (const auto m = r.match(t); m.hasMatch()) if (const auto d = lerData(m.captured(1), hoje)) return resp(*d);
    if (const auto m = hora.match(t); m.hasMatch() && (!m.captured(1).isEmpty() || t.startsWith(QLatin1String("que")) || t == QLatin1String("hora certa"))) {
        if (m.captured(1).isEmpty()) return {agora.toString(QStringLiteral("HH:mm")), porExtenso(hoje), agora.toString(QStringLiteral("HH:mm")), QStringLiteral("hora")};
        static const QHash<QString, QPair<QString, QString>> cid{{"lisboa", {"Europe/Lisbon", "Lisboa"}}, {"portugal", {"Europe/Lisbon", "Portugal"}}, {"londres", {"Europe/London", "Londres"}}, {"paris", {"Europe/Paris", "Paris"}}, {"franca", {"Europe/Paris", "França"}}, {"madri", {"Europe/Madrid", "Madri"}}, {"espanha", {"Europe/Madrid", "Espanha"}}, {"roma", {"Europe/Rome", "Roma"}}, {"italia", {"Europe/Rome", "Itália"}}, {"berlim", {"Europe/Berlin", "Berlim"}}, {"alemanha", {"Europe/Berlin", "Alemanha"}},
            {"moscou", {"Europe/Moscow", "Moscou"}}, {"nova york", {"America/New_York", "Nova York"}}, {"nova iorque", {"America/New_York", "Nova York"}}, {"miami", {"America/New_York", "Miami"}}, {"orlando", {"America/New_York", "Orlando"}}, {"chicago", {"America/Chicago", "Chicago"}}, {"los angeles", {"America/Los_Angeles", "Los Angeles"}}, {"california", {"America/Los_Angeles", "Califórnia"}}, {"toronto", {"America/Toronto", "Toronto"}}, {"mexico", {"America/Mexico_City", "Cidade do México"}},
            {"buenos aires", {"America/Argentina/Buenos_Aires", "Buenos Aires"}}, {"argentina", {"America/Argentina/Buenos_Aires", "Argentina"}}, {"santiago", {"America/Santiago", "Santiago"}}, {"chile", {"America/Santiago", "Chile"}}, {"toquio", {"Asia/Tokyo", "Tóquio"}}, {"japao", {"Asia/Tokyo", "Japão"}}, {"seul", {"Asia/Seoul", "Seul"}}, {"coreia", {"Asia/Seoul", "Coreia do Sul"}}, {"pequim", {"Asia/Shanghai", "Pequim"}}, {"china", {"Asia/Shanghai", "China"}}, {"dubai", {"Asia/Dubai", "Dubai"}}, {"india", {"Asia/Kolkata", "Índia"}}, {"sydney", {"Australia/Sydney", "Sydney"}}, {"australia", {"Australia/Sydney", "Sydney"}},
            {"brasilia", {"America/Sao_Paulo", "Brasília"}}, {"sao paulo", {"America/Sao_Paulo", "São Paulo"}}, {"rio de janeiro", {"America/Sao_Paulo", "Rio de Janeiro"}}, {"recife", {"America/Recife", "Recife"}}, {"fortaleza", {"America/Fortaleza", "Fortaleza"}}, {"manaus", {"America/Manaus", "Manaus"}}, {"cuiaba", {"America/Cuiaba", "Cuiabá"}}, {"rio branco", {"America/Rio_Branco", "Rio Branco"}}, {"acre", {"America/Rio_Branco", "Acre"}}, {"noronha", {"America/Noronha", "Fernando de Noronha"}}, {"angola", {"Africa/Luanda", "Angola"}}, {"luanda", {"Africa/Luanda", "Luanda"}}, {"maputo", {"Africa/Maputo", "Maputo"}}, {"utc", {"UTC", "UTC"}}};
        const auto c = cid.value(m.captured(1));
        const QTimeZone z(c.first.toUtf8());
        if (!z.isValid()) return {};
        const QDateTime l = agora.toTimeZone(z);
        const int dif = (l.offsetFromUtc() - agora.offsetFromUtc()) / 60;
        const QString d = dif == 0 ? QStringLiteral("a mesma hora daqui") : QStringLiteral("%1h%2 %3").arg(std::abs(dif) / 60).arg(std::abs(dif) % 60 ? QStringLiteral("%1").arg(std::abs(dif) % 60, 2, 10, QLatin1Char('0')) : QString()).arg(dif > 0 ? QStringLiteral("à frente daqui") : QStringLiteral("atrás daqui"));
        return {l.toString(QStringLiteral("HH:mm")), QStringLiteral("%1, %2, %3").arg(c.second, br().toString(l.date(), QStringLiteral("dddd")), d), l.toString(QStringLiteral("HH:mm")), QStringLiteral("hora")};
    }
    // só a data ("13 de março", "natal", "13/03/2027")
    static const QRegularExpression soData(QStringLiteral("^(\\d{1,2} de [a-z]+( de \\d{4})?|\\d{1,2}/\\d{1,2}/\\d{2,4}|natal|pascoa|carnaval|dia das maes|dia dos pais|reveillon|ano novo|corpus christi|sexta-feira santa|amanha|ontem|depois de amanha)( \\d{4}| de \\d{4})?$"));
    if (soData.match(t).hasMatch()) if (const auto d = lerData(t, hoje)) return resp(*d);
    return {};
}
}
