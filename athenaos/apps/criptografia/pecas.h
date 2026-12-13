#pragma once
// Peças de fora usadas pelo cofre forte: o chip de segurança do PC (TPM, pelo tpm2-tools), chaves de segurança
// FIDO2 (YubiKey e parecidas, pelo fido2-tools) e pendrives-chave. Tudo síncrono: chamar fora da linha da tela.
#include <QByteArray>
#include <QString>
#include <QStringList>
#include <QVariantList>

namespace Tpm
{
bool presente();
// sela um segredo no chip, protegido por "auth" (derivado da senha): o chip conta as tentativas erradas
bool selar(const QByteArray &auth, const QByteArray &segredo, QByteArray *pub, QByteArray *priv);
// devolve o segredo; *travado = o chip bloqueou por tentativas demais
bool abrir(const QByteArray &auth, const QByteArray &pub, const QByteArray &priv, QByteArray *segredo, bool *travado);
int tentativasRestantes();   // -1 se não souber
void limitarTentativas();     // 5 tentativas; libera uma a cada 10 min
}

namespace Fido
{
bool disponivel();                  // fido2-tools instalado
QStringList dispositivos();         // /dev/hidrawN de chaves conectadas
QString nome(const QString &dispositivo);
// cria uma credencial com hmac-secret (pede um toque na chave)
bool criar(const QString &dispositivo, QByteArray *credencial);
// segredo de 32 bytes da credencial para o "sal" dado (pede um toque)
bool segredo(const QString &dispositivo, const QByteArray &credencial, const QByteArray &sal, QByteArray *saida);
}

namespace Pendrive
{
// pendrives e HDs externos montados: [{raiz, nome}]
QVariantList montados();
QString arquivoChave(const QString &raiz, const QString &cofre, const QString &chave);
}
