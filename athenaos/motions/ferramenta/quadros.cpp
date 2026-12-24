// Ferramenta de teste: desenha o motion de um ícone (o mesmo componente QML da Athena) em instantes
// escolhidos e salva cada quadro em PNG, para comparar pixel a pixel com o motion aprovado.
// uso: athena-motion-quadros <pasta-qml> <icone> <tamanho> <saida> <quadro1> <quadro2> ...
#include <QDir>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickImageProvider>
#include <QQuickItem>
#include <QQuickWindow>
#include <QQuickView>
#include <QThread>
#include <QTimer>
#include <cstdio>
#include "../../shell/doca/calendario_vivo.h"

// o Calendário escreve o dia de verdade: aqui, sempre véspera e dia de Natal, para os quadros não mudarem a cada teste
struct DataFixa : QQuickImageProvider {
    DataFixa() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QImage im = CalendarioVivo::texto(pedido.width() > 0 ? pedido.width() : 62, QDate(2026, 12, id.startsWith(QLatin1String("ontem")) ? 24 : 25));
        if (size) *size = im.size();
        return im;
    }
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    const QStringList a = app.arguments();
    if (a.size() < 6) { std::fprintf(stderr, "uso: %s pasta-qml icone tamanho saida ms...\n", argv[0]); return 2; }
    const QString pasta = a[1], icone = a[2], saida = a[4];
    const int tam = a[3].toInt();
    QDir().mkpath(saida);

    QQuickView view;
    view.setColor(Qt::black);
    view.setResizeMode(QQuickView::SizeRootObjectToView);
    view.resize(tam, tam);
    view.engine()->addImageProvider(QStringLiteral("athena-data"), new DataFixa);
    view.engine()->addImportPath(pasta + QStringLiteral("/.."));
    const QString qml = QStringLiteral(
        "import QtQuick\nimport \"file://%1\" as M\nItem { width: %2; height: %2\n"
        " property alias pos: m.pos\n property alias pronto: m.carregada\n"
        " M.IconeMotion { id: m; anchors.fill: parent; icone: \"%3\"; teste: true } }\n").arg(pasta).arg(tam).arg(icone);
    QQmlComponent comp(view.engine());
    comp.setData(qml.toUtf8(), QUrl::fromLocalFile(pasta + QStringLiteral("/teste.qml")));
    if (comp.isError()) { for (const auto &e : comp.errors()) std::fprintf(stderr, "%s\n", qPrintable(e.toString())); return 1; }
    auto *raiz = qobject_cast<QQuickItem *>(comp.create());
    if (!raiz) return 1;
    view.setContent(QUrl(), &comp, raiz);
    view.show();
    for (int i = 0; i < 400 && !raiz->property("pronto").toBool(); ++i) { app.processEvents(); QThread::msleep(10); }
    std::printf("folha carregada: %d\n", raiz->property("pronto").toBool());
    // argumentos: números de quadro do flipbook (192 por segundo)
    for (int i = 5; i < a.size(); ++i) {
        raiz->setProperty("pos", a[i].toDouble() + 0.5);
        for (int j = 0; j < 4; ++j) { app.processEvents(); QThread::msleep(4); }
        const QImage img = view.grabWindow();
        img.save(QStringLiteral("%1/%2-%3.png").arg(saida, icone).arg(a[i].toInt(), 4, 10, QLatin1Char('0')));
    }
    std::printf("ok %s\n", qPrintable(icone));
    return 0;
}
