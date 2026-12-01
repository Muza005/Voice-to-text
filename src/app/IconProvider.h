#pragma once

#include <QIcon>
#include <QQuickImageProvider>

// image://icon/<lucide-name>?color=%23rrggbb — the Lucide SVGs from resources, tinted and
// rendered at the requested size, so icons stay sharp at any scale.
class IconProvider : public QQuickImageProvider
{
public:
    IconProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

// image://appicon/<accent> (indigo, coral, teal, plum), optionally "?rec=1" for the red dot:
// the program icon with its background in the accent colour (Brand: "the icon colour follows the
// chosen accent"). The same picture is the window, taskbar and tray icon.
class AppIconProvider : public QQuickImageProvider
{
public:
    AppIconProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    // resources/icons/app.svg (or app-rec.svg) with the indigo background replaced by the accent.
    static QByteArray svg(const QString &accent, bool recording = false);
    static QImage image(const QString &accent, int side, bool recording = false);
    // Every size a window, the taskbar and the tray ask for, drawn from the SVG.
    static QIcon icon(const QString &accent, bool recording = false);
};
