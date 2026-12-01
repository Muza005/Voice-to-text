#include "IconProvider.h"

#include <QFile>
#include <QPainter>
#include <QSvgRenderer>
#include <QUrlQuery>

#include <algorithm>

IconProvider::IconProvider()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
}

QImage IconProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    const int q = id.indexOf(QLatin1Char('?'));
    const QString name = q < 0 ? id : id.left(q);
    const QString color = q < 0 ? QStringLiteral("#000000") : QUrlQuery(id.mid(q + 1)).queryItemValue(QStringLiteral("color"), QUrl::FullyDecoded);

    QFile f(QStringLiteral(":/icons/lucide/%1.svg").arg(name));
    QByteArray svg = f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    svg.replace("currentColor", color.toUtf8());
    // fill=1: solid shape in the same colour (the favourite heart).
    if (q >= 0 && QUrlQuery(id.mid(q + 1)).queryItemValue(QStringLiteral("fill")) == QLatin1String("1"))
        svg.replace("fill=\"none\"", "fill=\"" + color.toUtf8() + "\"");

    // Always square and never empty, whatever size Qt asks for (it multiplies by the display scale).
    const int side = std::max({requestedSize.width(), requestedSize.height(), 24});
    const QSize out(side, side);
    QImage img(out, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QSvgRenderer r(svg);
    if (r.isValid()) {
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing);
        r.render(&p, QRectF(0, 0, side, side));
    }
    if (size)
        *size = out;
    return img;
}
