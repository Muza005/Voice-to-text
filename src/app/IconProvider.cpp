#include "IconProvider.h"

#include "core/AppSettings.h"

#include <QFile>
#include <QPainter>
#include <QPixmap>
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

AppIconProvider::AppIconProvider()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
}

QByteArray AppIconProvider::svg(const QString &accent, bool recording)
{
    QFile f(recording ? QStringLiteral(":/icons/app-rec.svg") : QStringLiteral(":/icons/app.svg"));
    QByteArray s = f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    // The background is the only indigo in the file.
    s.replace("fill=\"#4f46e5\"", "fill=\"" + AppSettings::accentColor(accent).toUtf8() + "\"");
    return s;
}

QImage AppIconProvider::image(const QString &accent, int side, bool recording)
{
    QImage img(side, side, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QSvgRenderer r(svg(accent, recording));
    if (r.isValid()) {
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing);
        r.render(&p, QRectF(0, 0, side, side));
    }
    return img;
}

QIcon AppIconProvider::icon(const QString &accent, bool recording)
{
    QIcon icon;
    for (int side : {16, 20, 24, 32, 40, 48, 64, 96, 128, 256})
        icon.addPixmap(QPixmap::fromImage(image(accent, side, recording)));
    return icon;
}

QImage AppIconProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    const int q = id.indexOf(QLatin1Char('?'));
    const QString accent = q < 0 ? id : id.left(q);
    const bool rec = q >= 0 && QUrlQuery(id.mid(q + 1)).queryItemValue(QStringLiteral("rec")) == QLatin1String("1");
    const int side = std::max({requestedSize.width(), requestedSize.height(), 24});
    if (size)
        *size = QSize(side, side);
    return image(accent, side, rec);
}
