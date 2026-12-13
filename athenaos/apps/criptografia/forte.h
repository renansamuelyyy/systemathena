#pragma once
// Cofre forte: as peças de criptografia (sem tela).
//
// O cofre é um arquivo de tamanho fixo, todo embaralhado (AES-256-XTS, dm-crypt "plain": sem cabeçalho, sem marca).
// Os primeiros 75% são o cofre; os últimos 25% são uma reserva cheia de dados aleatórios, onde pode morar um cofre
// escondido (não há como saber se existe).
//
// Chaves:
//   K  = chave dos dados (64 bytes, aleatória)                      → abre a área do cofre
//   M  = chave do meio (32 bytes, aleatória)
//   para cada chave física i:  fechadura_i = AES-GCM( HKDF(Argon2id(senha) ‖ segredo_i), M )
//   sem o chip:                 fechaduraK  = AES-GCM( HKDF(M), K )
//   com o chip (TPM):           fechaduraK  = AES-GCM( HKDF(M ‖ T), K ), com T selado no chip pela senha
//   código de recuperação:      fechaduraR  = AES-GCM( HKDF(Argon2id(código)), K )   (abre em qualquer PC)
//   cofre escondido:            Kesc = HKDF(Argon2id(senha escondida, sal do cofre) ‖ segredo_i)  (nada guardado)
#include <QByteArray>
#include <QJsonObject>
#include <QString>
#include <functional>

namespace Forte
{
constexpr quint64 MiB = 1024ull * 1024ull;

void limpar(QByteArray &b);
QByteArray aleatorio(int n);
// Argon2id: 512 MiB de memória, 3 passadas (≈1 s num PC comum): adivinhar senhas fica caro demais
QByteArray argon(const QByteArray &senha, const QByteArray &sal, quint32 memoriaKiB = 512 * 1024, quint32 passadas = 3);
QByteArray hkdf(const QByteArray &entrada, const QByteArray &rotulo, int tamanho);
QByteArray selar(const QByteArray &chave, const QByteArray &dado, const QByteArray &rotulo);
bool abrirSelo(const QByteArray &chave, const QByteArray &selo, const QByteArray &rotulo, QByteArray *dado);
bool iguais(const QByteArray &a, const QByteArray &b);   // comparação em tempo constante

// código de recuperação: 6 grupos de 4 (alfabeto sem I, L, O, U), 120 bits
QString gerarCodigo();
QByteArray normalizarCodigo(const QString &codigo);   // vazio se não for um código válido

// enche [inicio, inicio+tamanho) do arquivo com dados que parecem aleatórios (AES-256-CTR, chave descartada)
bool encher(const QString &arquivo, quint64 inicio, quint64 tamanho, const std::function<bool(double)> &progresso);

// as áreas do arquivo
struct Areas {
    quint64 cofreInicio, cofreTamanho, reservaInicio, reservaTamanho;
};
Areas areas(quint64 tamanhoTotal);
}
