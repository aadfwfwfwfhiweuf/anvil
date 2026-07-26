#include "AnimatedIcon.h"

#include <QAbstractButton>
#include <QAction>
#include <QEvent>
#include <QPainter>
#include <QPropertyAnimation>
#include <QSvgRenderer>
#include <QTransform>
#include <QVariantAnimation>
#include <QtMath>

// ------------------------- AnimatedIcon -------------------------

AnimatedIcon::AnimatedIcon(QObject *parent) : QObject(parent)
{
    timer.setSingleShot(false);
    connect(&timer, &QTimer::timeout, this, &AnimatedIcon::advanceFrame);
}

AnimatedIcon::~AnimatedIcon()
{
    stop();
}

void AnimatedIcon::buildFrames(const QString &iconResourcePath, int frameCount)
{
    frames.clear();
    frames.reserve(frameCount);

    QSvgRenderer renderer(iconResourcePath);
    if (!renderer.isValid()) {
        return;
    }

    const int dim = 64; // render at a fixed internal resolution, Qt scales down as needed
    for (int i = 0; i < frameCount; i++) {
        QPixmap pixmap(dim, dim);
        pixmap.fill(Qt::transparent);

        QPainter painter(&pixmap);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setRenderHint(QPainter::SmoothPixmapTransform);

        const qreal angle = 360.0 * static_cast<qreal>(i) / static_cast<qreal>(frameCount);
        painter.translate(dim / 2.0, dim / 2.0);
        painter.rotate(angle);
        painter.translate(-dim / 2.0, -dim / 2.0);

        renderer.render(&painter);
        painter.end();

        frames.append(QIcon(pixmap));
    }
}

void AnimatedIcon::attachTo(QAction *action, const QString &iconResourcePath, int frameCount,
                             int intervalMs)
{
    if (!action) {
        return;
    }
    targetAction = action;
    originalIcon = action->icon();
    buildFrames(iconResourcePath, frameCount);
    timer.setInterval(intervalMs);
    currentFrame = 0;
}

void AnimatedIcon::start()
{
    if (running || frames.isEmpty() || targetAction.isNull()) {
        return;
    }
    running = true;
    currentFrame = 0;
    timer.start();
}

void AnimatedIcon::stop()
{
    if (!running) {
        return;
    }
    running = false;
    timer.stop();
    if (!targetAction.isNull()) {
        targetAction->setIcon(originalIcon);
    }
}

void AnimatedIcon::advanceFrame()
{
    if (targetAction.isNull() || frames.isEmpty()) {
        stop();
        return;
    }
    currentFrame = (currentFrame + 1) % frames.size();
    targetAction->setIcon(frames[currentFrame]);
}

// ------------------------- HoverIconEffect -------------------------

void HoverIconEffect::installOn(QAbstractButton *button)
{
    if (!button) {
        return;
    }
    // Avoid double-installation on the same button.
    static const char *kInstalledProperty = "_anvilHoverEffectInstalled";
    if (button->property(kInstalledProperty).toBool()) {
        return;
    }
    button->setProperty(kInstalledProperty, true);

    // Parented to the button so it's cleaned up automatically.
    new HoverIconEffect(button);
}

HoverIconEffect::HoverIconEffect(QAbstractButton *button) : QObject(button), button(button)
{
    button->installEventFilter(this);
}

bool HoverIconEffect::eventFilter(QObject *watched, QEvent *event)
{
    if (watched != button) {
        return QObject::eventFilter(watched, event);
    }

    switch (event->type()) {
    case QEvent::Enter: {
        auto *anim = new QVariantAnimation(this);
        anim->setStartValue(button->iconSize());
        const QSize base = button->property("_anvilBaseIconSize").isValid()
                ? button->property("_anvilBaseIconSize").toSize()
                : button->iconSize();
        if (!button->property("_anvilBaseIconSize").isValid()) {
            button->setProperty("_anvilBaseIconSize", base);
        }
        const QSize grown = base * 1.12;
        anim->setEndValue(grown);
        anim->setDuration(120);
        anim->setEasingCurve(QEasingCurve::OutCubic);
        connect(anim, &QVariantAnimation::valueChanged, button, [this](const QVariant &v) {
            if (button) {
                button->setIconSize(v.toSize());
            }
        });
        anim->start(QAbstractAnimation::DeleteWhenStopped);
        break;
    }
    case QEvent::Leave: {
        const QSize base = button->property("_anvilBaseIconSize").isValid()
                ? button->property("_anvilBaseIconSize").toSize()
                : button->iconSize();
        auto *anim = new QVariantAnimation(this);
        anim->setStartValue(button->iconSize());
        anim->setEndValue(base);
        anim->setDuration(120);
        anim->setEasingCurve(QEasingCurve::OutCubic);
        connect(anim, &QVariantAnimation::valueChanged, button, [this](const QVariant &v) {
            if (button) {
                button->setIconSize(v.toSize());
            }
        });
        anim->start(QAbstractAnimation::DeleteWhenStopped);
        break;
    }
    default:
        break;
    }
    return QObject::eventFilter(watched, event);
}
