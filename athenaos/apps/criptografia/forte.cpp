#include "forte.h"
#include <QFile>
#include <argon2.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/kdf.h>
#include <openssl/rand.h>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>

namespace Forte
{
void limpar(QByteArray &b)
{
    if (!b.isEmpty()) OPENSSL_cleanse(b.data(), b.size());
    b.clear();
}

QByteArray aleatorio(int n)
{
    QByteArray b(n, Qt::Uninitialized);
    if (RAND_bytes(reinterpret_cast<unsigned char *>(b.data()), n) != 1) qFatal("athena-cofre: sem aleatoriedade do sistema");
    return b;
}

QByteArray argon(const QByteArray &senha, const QByteArray &sal, quint32 memoriaKiB, quint32 passadas)
{
    QByteArray saida(64, '\0');
    const int r = argon2id_hash_raw(passadas, memoriaKiB, 4, senha.constData(), size_t(senha.size()), sal.constData(), size_t(sal.size()), saida.data(),
                                    size_t(saida.size()));
    if (r != ARGON2_OK) { limpar(saida); return {}; }
    return saida;
}

QByteArray hkdf(const QByteArray &entrada, const QByteArray &rotulo, int tamanho)
{
    QByteArray saida(tamanho, '\0');
    EVP_PKEY_CTX *c = EVP_PKEY_CTX_new_id(EVP_PKEY_HKDF, nullptr);
    bool ok = c && EVP_PKEY_derive_init(c) > 0 && EVP_PKEY_CTX_set_hkdf_md(c, EVP_sha512()) > 0
              && EVP_PKEY_CTX_set1_hkdf_key(c, reinterpret_cast<const unsigned char *>(entrada.constData()), entrada.size()) > 0
              && EVP_PKEY_CTX_add1_hkdf_info(c, reinterpret_cast<const unsigned char *>(rotulo.constData()), rotulo.size()) > 0;
    size_t n = size_t(tamanho);
    ok = ok && EVP_PKEY_derive(c, reinterpret_cast<unsigned char *>(saida.data()), &n) > 0 && n == size_t(tamanho);
    EVP_PKEY_CTX_free(c);
    if (!ok) { limpar(saida); return {}; }
    return saida;
}

// selo = nonce (12) ‖ cifrado ‖ etiqueta (16); a chave é reduzida a 32 bytes com HKDF
QByteArray selar(const QByteArray &chave, const QByteArray &dado, const QByteArray &rotulo)
{
    QByteArray k = hkdf(chave, "athena-cofre selo " + rotulo, 32);
    const QByteArray nonce = aleatorio(12);
    QByteArray saida = nonce + QByteArray(dado.size() + 16, '\0');
    EVP_CIPHER_CTX *c = EVP_CIPHER_CTX_new();
    int n = 0, m = 0;
    bool ok = c && EVP_EncryptInit_ex(c, EVP_aes_256_gcm(), nullptr, reinterpret_cast<const unsigned char *>(k.constData()),
                                      reinterpret_cast<const unsigned char *>(nonce.constData())) == 1
              && EVP_EncryptUpdate(c, nullptr, &n, reinterpret_cast<const unsigned char *>(rotulo.constData()), rotulo.size()) == 1
              && EVP_EncryptUpdate(c, reinterpret_cast<unsigned char *>(saida.data() + 12), &n, reinterpret_cast<const unsigned char *>(dado.constData()), dado.size()) == 1
              && EVP_EncryptFinal_ex(c, reinterpret_cast<unsigned char *>(saida.data() + 12 + n), &m) == 1
              && EVP_CIPHER_CTX_ctrl(c, EVP_CTRL_GCM_GET_TAG, 16, saida.data() + 12 + dado.size()) == 1;
    EVP_CIPHER_CTX_free(c);
    limpar(k);
    return ok ? saida : QByteArray();
}

bool abrirSelo(const QByteArray &chave, const QByteArray &selo, const QByteArray &rotulo, QByteArray *dado)
{
    if (selo.size() < 12 + 16) return false;
    QByteArray k = hkdf(chave, "athena-cofre selo " + rotulo, 32);
    const int tam = selo.size() - 12 - 16;
    QByteArray saida(tam, '\0');
    EVP_CIPHER_CTX *c = EVP_CIPHER_CTX_new();
    int n = 0, m = 0;
    QByteArray etiqueta = selo.right(16);
    bool ok = c && EVP_DecryptInit_ex(c, EVP_aes_256_gcm(), nullptr, reinterpret_cast<const unsigned char *>(k.constData()),
                                      reinterpret_cast<const unsigned char *>(selo.constData())) == 1
              && EVP_DecryptUpdate(c, nullptr, &n, reinterpret_cast<const unsigned char *>(rotulo.constData()), rotulo.size()) == 1
              && EVP_DecryptUpdate(c, reinterpret_cast<unsigned char *>(saida.data()), &n, reinterpret_cast<const unsigned char *>(selo.constData() + 12), tam) == 1
              && EVP_CIPHER_CTX_ctrl(c, EVP_CTRL_GCM_SET_TAG, 16, etiqueta.data()) == 1
              && EVP_DecryptFinal_ex(c, reinterpret_cast<unsigned char *>(saida.data() + n), &m) == 1;
    EVP_CIPHER_CTX_free(c);
    limpar(k);
    if (!ok) { limpar(saida); return false; }
    *dado = saida;
    return true;
}

bool iguais(const QByteArray &a, const QByteArray &b)
{
    return a.size() == b.size() && CRYPTO_memcmp(a.constData(), b.constData(), size_t(a.size())) == 0;
}

static const char ALFABETO[] = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";   // Crockford: sem I, L, O, U

QString gerarCodigo()
{
    QByteArray b = aleatorio(15);   // 120 bits = 24 letras de 5 bits
    QString s;
    quint32 acum = 0;
    int bits = 0;
    for (char ch : std::as_const(b)) {
        acum = (acum << 8) | quint8(ch);
        bits += 8;
        while (bits >= 5) {
            bits -= 5;
            s += QLatin1Char(ALFABETO[(acum >> bits) & 31]);
        }
    }
    limpar(b);
    QString r;
    for (int i = 0; i < 24; ++i) {
        if (i && i % 4 == 0) r += QLatin1Char('-');
        r += s[i];
    }
    return r;
}

QByteArray normalizarCodigo(const QString &codigo)
{
    QByteArray r;
    for (QChar ch : codigo.toUpper()) {
        char c = ch.toLatin1();
        if (c == '-' || c == ' ') continue;
        if (c == 'O') c = '0';
        if (c == 'I' || c == 'L') c = '1';
        if (c == 0 || !std::strchr(ALFABETO, c)) return {};
        r += c;
    }
    return r.size() == 24 ? r : QByteArray();
}

bool encher(const QString &arquivo, quint64 inicio, quint64 tamanho, const std::function<bool(double)> &progresso)
{
    const int fd = ::open(QFile::encodeName(arquivo).constData(), O_WRONLY | O_CLOEXEC);
    if (fd < 0) return false;
    QByteArray chave = aleatorio(32), iv = aleatorio(16);
    EVP_CIPHER_CTX *c = EVP_CIPHER_CTX_new();
    bool ok = c && EVP_EncryptInit_ex(c, EVP_aes_256_ctr(), nullptr, reinterpret_cast<const unsigned char *>(chave.constData()),
                                      reinterpret_cast<const unsigned char *>(iv.constData())) == 1;
    limpar(chave);
    constexpr int BLOCO = 4 * 1024 * 1024;
    QByteArray zeros(BLOCO, '\0'), saida(BLOCO, '\0');
    quint64 feito = 0;
    while (ok && feito < tamanho) {
        const int n = int(std::min<quint64>(BLOCO, tamanho - feito));
        int m = 0;
        ok = EVP_EncryptUpdate(c, reinterpret_cast<unsigned char *>(saida.data()), &m, reinterpret_cast<const unsigned char *>(zeros.constData()), n) == 1 && m == n;
        for (int escrito = 0; ok && escrito < n;) {
            const ssize_t w = ::pwrite(fd, saida.constData() + escrito, size_t(n - escrito), off_t(inicio + feito + quint64(escrito)));
            if (w <= 0) ok = false;
            else escrito += int(w);
        }
        feito += quint64(n);
        if (ok && progresso && (feito % (64 * MiB) == 0 || feito == tamanho)) ok = progresso(double(feito) / double(tamanho));
    }
    EVP_CIPHER_CTX_free(c);
    if (ok) ok = ::fsync(fd) == 0;
    ::close(fd);
    return ok;
}

Areas areas(quint64 tamanhoTotal)
{
    // tudo em múltiplos de 1 MiB; a reserva é 1/4 do total
    const quint64 total = tamanhoTotal / MiB * MiB;
    const quint64 reserva = (total / 4) / MiB * MiB;
    return {0, total - reserva, total - reserva, reserva};
}
}
