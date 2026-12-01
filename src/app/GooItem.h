#pragma once

#include <QColor>
#include <QQuickPaintedItem>

// The gooey thumb and drop of the canvas jelly slider. The canvas blurs the two shapes
// (feGaussianBlur, stdDeviation 8) and keeps alpha above about one half (feColorMatrix "22 -10"),
// so shapes closer than a few pixels melt together. The same here, on the CPU: the two shapes as
// one coverage mask, a separable Gaussian blur, the same alpha cut. Same look on every GPU.
class GooItem : public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(QColor color MEMBER m_color NOTIFY changed)
    // thumb: centre, radius, stretch (x and y scale)
    Q_PROPERTY(qreal thumbX MEMBER m_tx NOTIFY changed)
    Q_PROPERTY(qreal thumbY MEMBER m_ty NOTIFY changed)
    Q_PROPERTY(qreal thumbR MEMBER m_tr NOTIFY changed)
    Q_PROPERTY(qreal thumbSx MEMBER m_tsx NOTIFY changed)
    Q_PROPERTY(qreal thumbSy MEMBER m_tsy NOTIFY changed)
    // drop: centre and radius
    Q_PROPERTY(qreal dropX MEMBER m_dx NOTIFY changed)
    Q_PROPERTY(qreal dropY MEMBER m_dy NOTIFY changed)
    Q_PROPERTY(qreal dropR MEMBER m_dr NOTIFY changed)
public:
    explicit GooItem(QQuickItem *parent = nullptr);
    void paint(QPainter *p) override;

signals:
    void changed();

private:
    QColor m_color = Qt::white;
    qreal m_tx = 0, m_ty = 0, m_tr = 14, m_tsx = 1, m_tsy = 1;
    qreal m_dx = 0, m_dy = 0, m_dr = 9;
};
