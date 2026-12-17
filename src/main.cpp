#include <asteroidapp.h>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickView>
#include <QScreen>
#include <QScopedPointer>
#include <QUrl>
#include "httpfetcher.h"

int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(AsteroidApp::application(argc, argv));
    QScopedPointer<QQuickView> view(AsteroidApp::createView());

    HttpFetcher httpFetcher;
    view->rootContext()->setContextProperty(QStringLiteral("Http"), &httpFetcher);

    view->setSource(QUrl(QStringLiteral("qrc:/main.qml")));
    view->resize(app->primaryScreen()->size());
    view->show();

    return app->exec();
}
