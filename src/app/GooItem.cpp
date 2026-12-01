#include "app/GooItem.h"

#include <QImage>
#include <QPainter>
#include <QQuickWindow>

#include <algorithm>
#include <cmath>
#include <vector>

namespace {
constexpr double kSigma = 8.0; // canvas feGaussianBlur stdDeviation

// Separable Gaussian blur of a float image (the canvas filter blurs the drawn shapes as one).
void blur(std::vector<float> &img, int w, int h)
{
    static std::vector<float> kernel;
    const int rad = int(std::ceil(3 * kSigma));
    if (kernel.empty()) {
        double sum = 0;
        for (int i = -rad; i <= rad; ++i) {
            kernel.push_back(float(std::exp(-i * i / (2 * kSigma * kSigma))));
            sum += kernel.back();
        }
        for (float &k : kernel)
            k = float(k / sum);
    }
    std::vector<float> tmp(img.size());
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
            float acc = 0;
            for (int k = -rad; k <= rad; ++k) {
                const int xx = x + k;
                if (xx >= 0 && xx < w)
                    acc += img[y * w + xx] * kernel[k + rad];
            }
            tmp[y * w + x] = acc;
        }
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
            float acc = 0;
            for (int k = -rad; k <= rad; ++k) {
                const int yy = y + k;
                if (yy >= 0 && yy < h)
                    acc += tmp[yy * w + x] * kernel[k + rad];
            }
            img[y * w + x] = acc;
        }
}
} // namespace

GooItem::GooItem(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAntialiasing(true);
    connect(this, &GooItem::changed, this, [this] { update(); });
}

void GooItem::paint(QPainter *p)
{
    const qreal dpr = window() ? window()->effectiveDevicePixelRatio() : 1.0;
    // Only the area around the two shapes.
    const double pad = 3 * kSigma;
    const double tw = m_tr * m_tsx, th = m_tr * m_tsy;
    const double x0 = std::max(0.0, std::min(m_tx - tw, m_dx - m_dr) - pad);
    const double y0 = std::max(0.0, std::min(m_ty - th, m_dy - m_dr) - pad);
    const double x1 = std::min(width(), std::max(m_tx + tw, m_dx + m_dr) + pad);
    const double y1 = std::min(height(), std::max(m_ty + th, m_dy + m_dr) + pad);
    if (x1 <= x0 || y1 <= y0)
        return;
    // 1) the two shapes as one coverage mask, one cell per logical pixel (4 samples a cell)
    const int gw = int(std::ceil(x1 - x0)) + 1, gh = int(std::ceil(y1 - y0)) + 1;
    std::vector<float> field(size_t(gw) * gh, 0.f);
    auto inside = [&](double x, double y) {
        const double ex = (x - m_tx) / std::max(1e-3, m_tsx * m_tr), ey = (y - m_ty) / std::max(1e-3, m_tsy * m_tr);
        if (ex * ex + ey * ey <= 1)
            return true;
        return m_dr > 0.5 && (x - m_dx) * (x - m_dx) + (y - m_dy) * (y - m_dy) <= m_dr * m_dr;
    };
    for (int j = 0; j < gh; ++j)
        for (int i = 0; i < gw; ++i) {
            int n = 0;
            for (double sy : {0.25, 0.75})
                for (double sx : {0.25, 0.75})
                    n += inside(x0 + i + sx, y0 + j + sy);
            field[size_t(j) * gw + i] = n / 4.f;
        }
    // 2) blurred together
    blur(field, gw, gh);
    // 3) alpha cut of the canvas (feColorMatrix "22 -10"), per device pixel from the blurred field
    const int w = int(std::ceil((x1 - x0) * dpr)), h = int(std::ceil((y1 - y0) * dpr));
    QImage img(w, h, QImage::Format_ARGB32_Premultiplied);
    const QRgb c = m_color.rgb();
    const int cr = qRed(c), cg = qGreen(c), cb = qBlue(c);
    auto sample = [&](double fx, double fy) {
        fx = std::clamp(fx - 0.5, 0.0, gw - 1.001);
        fy = std::clamp(fy - 0.5, 0.0, gh - 1.001);
        const int ix = int(fx), iy = int(fy);
        const double ax = fx - ix, ay = fy - iy;
        const float *r0 = &field[size_t(iy) * gw + ix], *r1 = r0 + gw;
        return (r0[0] * (1 - ax) + r0[1] * ax) * (1 - ay) + (r1[0] * (1 - ax) + r1[1] * ax) * ay;
    };
    for (int j = 0; j < h; ++j) {
        QRgb *line = reinterpret_cast<QRgb *>(img.scanLine(j));
        for (int i = 0; i < w; ++i) {
            const double f = sample((i + 0.5) / dpr, (j + 0.5) / dpr);
            const double a = std::clamp(22 * f - 10, 0.0, 1.0);
            const int ai = int(a * 255 + 0.5);
            line[i] = qRgba(cr * ai / 255, cg * ai / 255, cb * ai / 255, ai);
        }
    }
    img.setDevicePixelRatio(dpr);
    p->drawImage(QPointF(x0, y0), img);
}
