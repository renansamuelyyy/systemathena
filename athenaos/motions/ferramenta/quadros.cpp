// Ferramenta de teste: desenha o motion de um ícone (o mesmo componente QML da Athena) em instantes
// escolhidos e salva cada quadro em PNG, para comparar pixel a pixel com o motion aprovado.
// uso: athena-motion-quadros <pasta-qml> <icone> <tamanho> <saida> <ms1> <ms2> ...
#include <QDir>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QQuickView>
#include <QThread>
#include <QTimer>
#include <cstdio>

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
    view.engine()->addImportPath(pasta + QStringLiteral("/.."));
    const QString qml = QStringLiteral(
        "import QtQuick\nimport \"file://%1\" as M\nItem { width: %2; height: %2\n"
        " property alias t: m.t\n property alias pronto: m.carregado\n"
        " M.IconeMotion { id: m; anchors.fill: parent; icone: \"%3\"; base: \"file://%1/pecas/%3\"; imagemRepouso: \"\"\n"
        "   property bool carregado: false\n   Component.onCompleted: carregado = carregar() } }\n").arg(pasta).arg(tam).arg(icone);
    QQmlComponent comp(view.engine());
    comp.setData(qml.toUtf8(), QUrl::fromLocalFile(pasta + QStringLiteral("/teste.qml")));
    if (comp.isError()) { for (const auto &e : comp.errors()) std::fprintf(stderr, "%s\n", qPrintable(e.toString())); return 1; }
    auto *raiz = qobject_cast<QQuickItem *>(comp.create());
    if (!raiz) return 1;
    view.setContent(QUrl(), &comp, raiz);
    view.show();
    for (int i = 0; i < 20; ++i) { app.processEvents(); QThread::msleep(20); }
    std::printf("carregado: %d\n", raiz->property("pronto").toBool());
    for (int i = 5; i < a.size(); ++i) {
        const double ms = a[i].toDouble();
        raiz->setProperty("t", ms);
        for (int j = 0; j < 6; ++j) { app.processEvents(); QThread::msleep(5); }
        const QImage img = view.grabWindow();
        img.save(QStringLiteral("%1/%2-%3.png").arg(saida, icone).arg(a[i]));
    }
    std::printf("ok %s\n", qPrintable(icone));
    return 0;
}
