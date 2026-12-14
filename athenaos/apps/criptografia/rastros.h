#pragma once
#include <QString>

// Depois de trancar um cofre: apaga o que o sistema guardou do conteúdo dele fora do cofre — miniaturas das
// fotos e vídeos, a lista de arquivos recentes e o histórico de uso do KDE. Roda em segundo plano.
void limparRastros(const QString &pastaDoCofre);
void limparRastrosAgora(const QString &pastaDoCofre);   // o mesmo, esperando terminar (vigia)
