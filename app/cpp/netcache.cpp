#include <QtGui/QIcon>
#include "netcache.h"
#include <QtGui/QGuiApplication>
#include <QtNetwork/QNetworkAccessManager>
#include <QtNetwork/QNetworkDiskCache>
#include <QtQml/QQmlNetworkAccessManagerFactory>
#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGRendererInterface>
#ifdef Q_OS_WIN
#include <windows.h>
#include <dwmapi.h>
#include <QtCore/QOperatingSystemVersion>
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
#ifdef Q_OS_WIN
    // Qt draws with Direct3D 11 by default; its flip-model swap chain ignores
    // the window's alpha, so DWM's blur behind the window never shows. OpenGL
    // output keeps the alpha, which is how Aero glass works with Qt. It costs
    // no more to draw. WMPOTIFY_D3D=1 switches back if a GPU driver has trouble.
    if (!qEnvironmentVariableIsSet("WMPOTIFY_D3D"))
        QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
#endif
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
// Windows glass. The client area is first opened up to DWM
// (DwmExtendFrameIntoClientArea), so Qt's see-through pixels show what DWM
// draws behind the window. Behind it:
//  - Windows 11 22H2 and later: the official acrylic backdrop
//    (DWMWA_SYSTEMBACKDROP_TYPE = DWMSBT_TRANSIENTWINDOW)
//  - Windows 10 / older 11: the taskbar's blur-behind
//    (SetWindowCompositionAttribute, ACCENT_ENABLE_BLURBEHIND), looked up at
//    run time so a Windows without it just shows the window unblurred.
namespace {
struct AccentPolicy { int state; int flags; unsigned color; int animation; };
struct CompositionData { int attribute; void *data; SIZE_T size; };
using SetWca = BOOL(WINAPI *)(HWND, CompositionData *);

void blur_behind(QWindow *w) {
    const HWND hwnd = reinterpret_cast<HWND>(w->winId());
    const MARGINS all{-1, -1, -1, -1};
    DwmExtendFrameIntoClientArea(hwnd, &all);

    if (QOperatingSystemVersion::current().microVersion() >= 22621) {
        const int acrylic = 3;  // DWMSBT_TRANSIENTWINDOW
        if (SUCCEEDED(DwmSetWindowAttribute(hwnd, 38 /* DWMWA_SYSTEMBACKDROP_TYPE */,
                                            &acrylic, sizeof(acrylic))))
            return;
    }
    static auto fn = reinterpret_cast<SetWca>(
        GetProcAddress(GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
    if (!fn)
        return;
    AccentPolicy accent{3 /* ACCENT_ENABLE_BLURBEHIND */, 0, 0, 0};
    CompositionData data{19 /* WCA_ACCENT_POLICY */, &accent, sizeof(accent)};
    fn(hwnd, &data);
}
}
#endif

namespace {
void apply_blur(QWindow *w) {
#ifdef Q_OS_WIN
    blur_behind(w);
#else
    KWindowEffects::enableBlurBehind(w, true);
#endif
}
}

void enable_blur(QQmlApplicationEngine &engine) {
    for (QObject *root : engine.rootObjects()) {
        QList<QWindow *> windows = root->findChildren<QWindow *>();
        if (auto *w = qobject_cast<QWindow *>(root))
            windows.prepend(w);
        for (QWindow *w : windows) {
            apply_blur(w);
            // a native window can be recreated when shown (and the mini
            // player is shown later): apply again each time it appears
            QObject::connect(w, &QWindow::visibleChanged, w, [w](bool shown) {
                if (shown)
                    apply_blur(w);
            });
        }
    }
}
