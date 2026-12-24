#pragma once
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QList>

// Etiquetas coloridas (Importante, Trabalho, Pessoal): guardadas no próprio arquivo, no atributo estendido
// "user.xdg.tags" (o padrão do freedesktop, o mesmo que o KDE usa), então valem em qualquer app.
namespace Etiquetas
{
QStringList nomes();                          // as etiquetas da lateral, na ordem
QString cor(const QString &etiqueta);
QStringList todas();                          // as sete cores da janela de Salvar (as três da lateral e mais quatro)
QStringList coresTodas();
QStringList doArquivo(const QString &caminho);
QStringList coresDe(const QString &caminho);
bool definir(const QString &caminho, const QStringList &etiquetas);
// procura na pasta pessoal (sem entrar em pastas ocultas) os arquivos com a etiqueta
QList<QUrl> procurar(const QString &etiqueta);
}
