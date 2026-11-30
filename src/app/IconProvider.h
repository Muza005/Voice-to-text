#pragma once

#include <QQuickImageProvider>

// image://icon/<lucide-name>?color=%23rrggbb — the Lucide SVGs from resources, tinted and
// rendered at the requested size, so icons stay sharp at any scale.
class IconProvider : public QQuickImageProvider
{
public:
    IconProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};
