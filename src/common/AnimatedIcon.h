#ifndef ANIMATEDICON_H
#define ANIMATEDICON_H

#include "CutterCommon.h"

#include <QIcon>
#include <QObject>
#include <QPixmap>
#include <QPointer>
#include <QTimer>

class QAbstractButton;
class QAction;
class QWidget;
class QToolButton;

/**
 * @brief Drives a continuously rotating QIcon for "busy" toolbar actions
 * (e.g. analysis running, decompiling, restart).
 *
 * Renders the base SVG icon at a set of pre-rotated angles once, then cycles
 * through them on a QTimer. This avoids re-rendering SVGs every frame and
 * keeps CPU usage negligible, so it's safe to leave running for the duration
 * of a long analysis.
 *
 * Usage:
 *   auto *spinner = new AnimatedIcon(this);
 *   spinner->attachTo(action, QStringLiteral(":/img/icons/spin.svg"));
 *   spinner->start();
 *   ...
 *   spinner->stop(); // restores the action's original icon
 */
class CUTTER_EXPORT AnimatedIcon : public QObject
{
    Q_OBJECT

public:
    explicit AnimatedIcon(QObject *parent = nullptr);
    ~AnimatedIcon() override;

    /**
     * @brief Attach this spinner to a QAction. While running, the action's
     * icon is swapped each tick; when stopped, the action's icon prior to
     * start() is restored.
     * @param action Action whose icon will be animated.
     * @param iconResourcePath Resource path (":/img/icons/...") of the base icon to spin.
     * @param frameCount Number of pre-rendered rotation frames (higher = smoother, more memory).
     * @param intervalMs Milliseconds between frames.
     */
    void attachTo(QAction *action, const QString &iconResourcePath, int frameCount = 24,
                  int intervalMs = 40);

    bool isRunning() const { return running; }

public slots:
    void start();
    void stop();

private slots:
    void advanceFrame();

private:
    QPointer<QAction> targetAction;
    QIcon originalIcon;
    QVector<QIcon> frames;
    QTimer timer;
    int currentFrame = 0;
    bool running = false;

    void buildFrames(const QString &iconResourcePath, int frameCount);
};

/**
 * @brief Installs a lightweight hover feedback effect (subtle scale + opacity)
 * on a toolbar button, purely via QPropertyAnimation on a custom effect - no
 * SVG re-rendering, so it's cheap enough to apply broadly across the toolbar.
 *
 * Usage:
 *   HoverIconEffect::installOn(myToolButton);
 */
class CUTTER_EXPORT HoverIconEffect : public QObject
{
    Q_OBJECT

public:
    /**
     * @brief Install hover animation on the given button. Safe to call once
     * per button; subsequent calls on the same button are no-ops.
     */
    static void installOn(QAbstractButton *button);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    explicit HoverIconEffect(QAbstractButton *button);

    QAbstractButton *button;
};

#endif // ANIMATEDICON_H
