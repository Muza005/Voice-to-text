#pragma once

#include <QElapsedTimer>
#include <QImage>
#include <QQuickPaintedItem>
#include <QTimer>
#include <QVector>

// Dust Delete of the canvas (motion kit data-ms-dust): a picture of a card breaks into 2 px grains of
// its own colours that blow away right to left. Same physics: each grain waits by how far right it
// is (0.56 s across the card, +0.16 s random, a little by distance from the middle line), flies
// left and up (50–200 px/s, 25–100 px/s) with a 60 px/s² fall and a sway, and fades in 1.15 s.
// One full-window layer; burst() adds a card.
class DustItem : public QQuickPaintedItem
{
    Q_OBJECT
public:
    explicit DustItem(QQuickItem *parent = nullptr);

    // image: the card grabbed with grabToImage; rect: where it is, in this item's coordinates.
    Q_INVOKABLE void burst(const QVariant &image, const QRectF &rect);
    void paint(QPainter *p) override;

private:
    struct Job
    {
        QVector<float> hx, hy, vx, vy, dl;
        QVector<quint32> col;
        double t0 = 0;
    };
    void tick();
    QVector<Job> m_jobs;
    QTimer m_timer;
    QElapsedTimer m_clock;
};
