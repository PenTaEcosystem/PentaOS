// penta-webview: mở một file QML có WebEngineView (qml6 không gọi QtWebEngineQuick::initialize).
//   penta-webview <file.qml> [app-id]
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#include <QUrl>

int main(int argc, char *argv[]) {
    // Máy 2 card (Intel + NVIDIA) trên Wayland: Chromium dựng bằng GPU ra màn đen → vẽ bằng CPU.
    if (qEnvironmentVariableIsEmpty("PENTA_WEBVIEW_GPU")) {
        QByteArray f = qgetenv("QTWEBENGINE_CHROMIUM_FLAGS");
        if (!f.contains("--disable-gpu")) qputenv("QTWEBENGINE_CHROMIUM_FLAGS", (f + " --disable-gpu").trimmed());
    }
    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    // penta-webview <file.qml> [app-id]: app-id cho biểu tượng trên thanh tác vụ (mặc định penta-studio)
    const QString appId = argc > 2 ? QString::fromLocal8Bit(argv[2]) : QStringLiteral("penta-studio");
    app.setApplicationName(appId == "penta-studio" ? QStringLiteral("PentaStudio") : appId);
    app.setDesktopFileName(appId);
    if (argc < 2) return 2;
    QQmlApplicationEngine engine;
    engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    if (engine.rootObjects().isEmpty()) return 1;
    return app.exec();
}
