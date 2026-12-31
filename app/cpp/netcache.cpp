#include <QtGui/QIcon>
#include "netcache.h"
#include <QtGui/QGuiApplication>
#include <QtNetwork/QNetworkAccessManager>
#include <QtNetwork/QNetworkDiskCache>
#include <QtQml/QQmlNetworkAccessManagerFactory>
#include <QtQuick/QQuickWindow>
#include <KWindowEffects>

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
    QGuiApplication::setOrganizationName(QStringLiteral("glassplayer"));
    QGuiApplication::setApplicationName(QStringLiteral("glassplayer"));
    QGuiApplication::setApplicationDisplayName(QStringLiteral("wmpotify"));
    QGuiApplication::setDesktopFileName(QStringLiteral("glassplayer"));
    // window / taskbar icon: the rendered wmpotify icon at every size
    QIcon icon;
    const QString dir = QStringLiteral("/mnt/data/glassplayer/icons/");
    for (int s : {16, 22, 24, 32, 48, 64, 128, 256})
        icon.addFile(dir + QStringLiteral("wmpotify_%1.png").arg(s), QSize(s, s));
    if (icon.isNull())
        icon = QIcon::fromTheme(QStringLiteral("wmpotify"));
    QGuiApplication::setWindowIcon(icon);
    // windows need an alpha channel so the glass areas can be see-through
    QQuickWindow::setDefaultAlphaBuffer(true);
}

void enable_blur(QQmlApplicationEngine &engine) {
    for (QObject *root : engine.rootObjects()) {
        QList<QWindow *> windows = root->findChildren<QWindow *>();
        if (auto *w = qobject_cast<QWindow *>(root))
            windows.prepend(w);
        for (QWindow *w : windows)
            KWindowEffects::enableBlurBehind(w, true);
    }
}
