#pragma once
#include <QImage>
#include <vector>
#include <QObject>
#include <QPointer>
#include <QWindow>

class KWindowShadow;

// A janela das Configurações não usa a barra de título do sistema: o cabeçalho (título da página e os três
// botões) faz parte do desenho. A sombra é a do próprio KWin (protocolo de sombra do KDE, a mesma das
// janelas com barra).
class Janela : public QObject
{
    Q_OBJECT
public:
    explicit Janela(QObject *pai = nullptr);
    // sombra do desenho (raio dos cantos em px; cor do claro ou do escuro)
    Q_INVOKABLE void preparar(QWindow *janela, int raio, bool escuro);
    Q_INVOKABLE void mover(QWindow *janela);
    Q_INVOKABLE void redimensionar(QWindow *janela, int bordas);   // Qt::Edges

private:
    QPointer<QWindow> m_janela;
    KWindowShadow *m_sombra = nullptr;
};

// desfoque (≈ gaussiano, 3 caixas) de uma camada de opacidade; usado na sombra e no molde dos ícones
void desfocarAlfa(std::vector<float> &a, int w, int h, int r);
