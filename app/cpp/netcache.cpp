#include <QtGui/QIcon>
#include "netcache.h"
#include <QtGui/QGuiApplication>
#include <QtNetwork/QNetworkAccessManager>
#include <QtNetwork/QNetworkDiskCache>
#include <QtQml/QQmlNetworkAccessManagerFactory>
#include <QtQuick/QQuickWindow>
#ifdef Q_OS_WIN
#include <windows.h>
#else
#include <KWindowEffects>
#endif
#include <QtCore/QUrl>
#include <QtQml/QQmlContext>

namespace {
class DiskCacheFactory : public QQmlNetworkAccessManagerFactory {
public:
    explicit DiskCacheFactory(QString dir) : m_dir(std::move(dir)) {}
    QNetworkAccessManager *create(QObject *parent) override {
        auto *nam = new QNetworkAccessManager(parent);
        auto *cache = new QNetworkDiskCache(nam);
        cache->setCacheDirectory(m_dir);
        cache->setMaximumCacheSize(qint64(300) * 1024 * 1024);
        nam->setCache(cache);
        return nam;
    }

private:
    QString m_dir;
};
} // namespace

void install_disk_cache(QQmlApplicationEngine &engine, rust::Str dir) {
    // the engine takes no ownership; the factory lives as long as the process
    static DiskCacheFactory *factory = nullptr;
    if (!factory) {
        factory = new DiskCacheFactory(QString::fromUtf8(dir.data(), int(dir.size())));
    }
    engine.setNetworkAccessManagerFactory(factory);
}

void setup_app_identity() {
    QGuiApplication::setOrganizationName(QStringLiteral("wmpotify-native"));
    QGuiApplication::setApplicationName(QStringLiteral("wmpotify-native"));
    QGuiApplication::setApplicationDisplayName(QStringLiteral("wmpotify-native"));
    QGuiApplication::setDesktopFileName(QStringLiteral("wmpotify-native"));
    // window / taskbar icon from the icon theme (installed by install.sh)
#ifndef Q_OS_WIN   // Windows: Qt uses the .exe icon (IDI_ICON1)
    QGuiApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("wmpotify-native"),
                                                    QIcon::fromTheme(QStringLiteral("audio-player"))));
#endif
    // windows need an alpha channel so the glass areas can be see-through
    QQuickWindow::setDefaultAlphaBuffer(true);
}

// Where QML loads the skin bitmaps from (Theme.skin): the downloaded
// WMPotify skin and its black-and-white copy for the dark theme.
void set_skin_roots(QQmlApplicationEngine &engine, rust::Str skin, rust::Str mono) {
    auto url = [](rust::Str p) {
        QString dir = QString::fromUtf8(p.data(), int(p.size()));
        if (!dir.endsWith(QLatin1Char('/')))
            dir += QLatin1Char('/');
        return QUrl::fromLocalFile(dir).toString();
    };
    engine.rootContext()->setContextProperty(QStringLiteral("skinRoot"), url(skin));
    engine.rootContext()->setContextProperty(QStringLiteral("skinRootMono"), url(mono));
}

#ifdef Q_OS_WIN
// Windows 10/11: the same blur-behind DWM gives the taskbar and Start menu
// (SetWindowCompositionAttribute, ACCENT_ENABLE_BLURBEHIND). It is looked up
// at run time, so a Windows without it just shows the window unblurred.
namespace {
struct AccentPolicy { int state; int flags; unsigned color; int animation; };
struct CompositionData { int attribute; void *data; SIZE_T size; };
using SetWca = BOOL(WINAPI *)(HWND, CompositionData *);

void blur_behind(QWindow *w) {
    static auto fn = reinterpret_cast<SetWca>(
        GetProcAddress(GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
    if (!fn)
        return;
    AccentPolicy accent{3 /* ACCENT_ENABLE_BLURBEHIND */, 0, 0, 0};
    CompositionData data{19 /* WCA_ACCENT_POLICY */, &accent, sizeof(accent)};
    fn(reinterpret_cast<HWND>(w->winId()), &data);
}
}
#endif

void enable_blur(QQmlApplicationEngine &engine) {
    for (QObject *root : engine.rootObjects()) {
        QList<QWindow *> windows = root->findChildren<QWindow *>();
        if (auto *w = qobject_cast<QWindow *>(root))
            windows.prepend(w);
        for (QWindow *w : windows)
#ifdef Q_OS_WIN
            blur_behind(w);
#else
            KWindowEffects::enableBlurBehind(w, true);
#endif
    }
}
