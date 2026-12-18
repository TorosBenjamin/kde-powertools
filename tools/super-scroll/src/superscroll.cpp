// Super+scroll: switch to the previous/next workspace.
// Super+Shift+scroll: same, taking the active window along.
//
// KWin scripts and QML effects can't bind the mouse wheel; only native effects
// can (registerAxisShortcut). This effect draws nothing, it only owns those
// four shortcuts. Must be rebuilt for every KWin version (see ../ensure-built.sh).
#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <effect/effectwindow.h>

#include <QAction>
#include <QElapsedTimer>

namespace KWin
{

class SuperScrollEffect : public Effect
{
    Q_OBJECT
public:
    SuperScrollEffect()
    {
        bind(Qt::MetaModifier, PointerAxisUp, -1, false);
        bind(Qt::MetaModifier, PointerAxisDown, +1, false);
        bind(Qt::MetaModifier | Qt::ShiftModifier, PointerAxisUp, -1, true);
        bind(Qt::MetaModifier | Qt::ShiftModifier, PointerAxisDown, +1, true);
        m_last.start();
    }

    bool isActive() const override
    {
        return false; // never paints anything
    }

private:
    void bind(Qt::KeyboardModifiers mods, PointerAxisDirection axis, int step, bool takeWindow)
    {
        auto *action = new QAction(this);
        connect(action, &QAction::triggered, this, [this, step, takeWindow] {
            go(step, takeWindow);
        });
        effects->registerAxisShortcut(mods, axis, action);
    }

    void go(int step, bool takeWindow)
    {
        // High-resolution wheels send several events per notch: one switch per
        // burst, otherwise a single notch can skip workspaces.
        if (m_last.isValid() && m_last.elapsed() < 150) {
            return;
        }
        m_last.restart();

        const QList<VirtualDesktop *> desktops = effects->desktops();
        const int i = desktops.indexOf(effects->currentDesktop()) + step;
        if (i < 0 || i >= desktops.size()) {
            return; // no wrap-around
        }
        VirtualDesktop *target = desktops[i];

        if (takeWindow) {
            EffectWindow *w = effects->activeWindow();
            if (w && !w->isDesktop() && !w->isDock() && !w->isSpecialWindow() && !w->isOnAllDesktops()) {
                effects->windowToDesktops(w, {target});
            }
        }
        effects->setCurrentDesktop(target);
    }

    QElapsedTimer m_last;
};

} // namespace KWin

KWIN_EFFECT_FACTORY(KWin::SuperScrollEffect, "superscroll.json")

#include "superscroll.moc"
