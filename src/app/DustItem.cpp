#include "app/DustItem.h"

#include <QPainter>
#include <QQuickWindow>
#include <QRandomGenerator>

#include <cmath>

DustItem::DustItem(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAcceptedMouseButtons(Qt::NoButton);
    m_clock.start();
    m_timer.setTimerType(Qt::PreciseTimer);
    m_timer.setInterval(16);
    connect(&m_timer, &QTimer::timeout, this, &DustItem::tick);
}

void DustItem::burst(const QVariant &image, const QRectF &rect)
{
    QImage img = image.value<QImage>().convertToFormat(QImage::Format_ARGB32);
    if (img.isNull() || rect.width() < 1 || rect.height() < 1)
        return;
    const double sx = img.width() / rect.width(), sy = img.height() / rect.height();
    Job j;
    j.t0 = m_clock.elapsed() / 1000.0;
    auto *rng = QRandomGenerator::global();
    const double w = rect.width(), ch = rect.height();
    for (double y = 0; y < rect.height(); y += 2)
        for (double x = 0; x < rect.width(); x += 2) {
            const int ix = int(std::round(x * sx)), iy = int(std::round(y * sy));
            if (ix >= img.width() || iy >= img.height())
                continue;
            const QRgb c = img.pixel(ix, iy);
            if (qAlpha(c) <= 24)
                continue;
            const double hx = rect.x() + x, hy = rect.y() + y;
            j.hx << float(hx);
            j.hy << float(hy);
            j.col << c;
            j.dl << float(((rect.x() + w - hx) / w) * 0.56 + rng->generateDouble() * 0.16 + std::abs(hy - (rect.y() + ch / 2)) * 0.0012);
            j.vx << float(-(50 + rng->generateDouble() * 150));
            j.vy << float(-(25 + rng->generateDouble() * 75));
        }
    m_jobs << j;
    if (!m_timer.isActive())
        m_timer.start();
    update();
}

void DustItem::tick()
{
    update();
    if (m_jobs.isEmpty())
        m_timer.stop();
}

void DustItem::paint(QPainter *p)
{
    if (m_jobs.isEmpty())
        return;
    const double now = m_clock.elapsed() / 1000.0;
    const qreal dpr = window() ? window()->effectiveDevicePixelRatio() : 1.0;
    const int W = int(std::ceil(width() * dpr)), H = int(std::ceil(height() * dpr));
    QImage frame(W, H, QImage::Format_ARGB32_Premultiplied);
    frame.fill(Qt::transparent);
    const int sz = std::max(1, int(std::round(2 * dpr)));
    for (int k = m_jobs.size() - 1; k >= 0; --k) {
        Job &j = m_jobs[k];
        int alive = 0;
        for (int i = 0; i < j.hx.size(); ++i) {
            const double age = now - j.t0 - j.dl[i];
            double x, y, a;
            if (age <= 0) {
                x = j.hx[i];
                y = j.hy[i];
                a = 1;
                ++alive;
            } else {
                x = j.hx[i] + j.vx[i] * age + std::sin(age * 4 + i) * 10 * age;
                y = j.hy[i] + j.vy[i] * age + 60 * age * age;
                a = 1 - age / 1.15;
                if (a > 0)
                    ++alive;
            }
            if (a <= 0)
                continue;
            const int ix = int(std::round(x * dpr)), iy = int(std::round(y * dpr));
            if (ix < 0 || iy < 0 || ix + sz >= W || iy + sz >= H)
                continue;
            const QRgb c = j.col[i];
            const int al = int(qAlpha(c) * a);
            const QRgb pc = qRgba(qRed(c) * al / 255, qGreen(c) * al / 255, qBlue(c) * al / 255, al);
            for (int yy = 0; yy < sz; ++yy) {
                QRgb *row = reinterpret_cast<QRgb *>(frame.scanLine(iy + yy)) + ix;
                for (int xx = 0; xx < sz; ++xx)
                    row[xx] = pc;
            }
        }
        if (!alive)
            m_jobs.removeAt(k);
    }
    frame.setDevicePixelRatio(dpr);
    p->drawImage(QPointF(0, 0), frame);
}
