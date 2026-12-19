#!/usr/bin/env python3
"""Assertions over the gnomeoverview debug log ("GOV {json}" lines).

usage: check.py OUTDIR SCENARIO
OUTDIR holds kwin.log (effect log) and marks ("<epoch ms> <name>" per line).
Prints one PASS/FAIL line per check; exit status 1 if any check fails.
"""
import json
import sys
from collections import defaultdict

TOL = 1.5  # px

out, scenario = sys.argv[1], sys.argv[2]

samples = []
for line in open(f"{out}/kwin.log", errors="replace"):
    i = line.find("GOV {")
    if i >= 0:
        try:
            samples.append(json.loads(line[i + 4:]))
        except json.JSONDecodeError:
            pass
marks = {}
for line in open(f"{out}/marks"):
    t, name = line.split()
    marks[name] = int(t)

wins = [s for s in samples if s["k"] == "win"]
pages = [s for s in samples if s["k"] == "page"]
results = []
WORKSPACE_SCENARIOS = {"stack", "switch", "doubletap", "afterswitch", "nostrip"}


def check(name, ok, detail=""):
    results.append(ok)
    print(f"  {'PASS' if ok else 'FAIL'}  {name}" + (f"  -- {detail}" if detail else ""))


def phase(rows, start, end):
    return [s for s in rows if marks[start] <= s["t"] < marks[end]]


def by_window(rows, page=None):
    d = defaultdict(list)
    for s in rows:
        if page is None or s["page"] == page:
            d[(s["id"], s["cap"])].append(s)
    return d


def monotonic_violations(series):
    """Worst step against the overall direction, and worst overshoot past the
    endpoints, for a sequence of numbers (px)."""
    if len(series) < 2:
        return 0.0, 0.0
    first, last = series[0], series[-1]
    sign = 1 if last >= first else -1
    back = max([0.0] + [-(b - a) * sign for a, b in zip(series, series[1:])])
    lo, hi = min(first, last), max(first, last)
    over = max([0.0] + [max(lo - v, v - hi) for v in series])
    return back, over


if not wins and scenario not in ("doubletap", "afterswitch"):
    check("log has samples", False, "no GOV lines (effect failed to load or DebugLog off?)")
    sys.exit(1)
check("log has samples", True, f"{len(wins)} window samples, {len(pages)} page samples")

close_start = "close"
open_end = "switch" if "switch" in marks else "close"
cur_at_close = next((s["cur"] for s in wins if s["t"] >= marks["close"]), None)

# 0. After closing, the overview is really gone (no more frames being drawn).
# Measured from when KWin actually handled the last close request (D-Bus calls
# into the nested session can be delayed by seconds), not from when the test
# sent it. Close animations take < 1.5 s even slowed down.
closes = [s["t"] for s in samples if s["k"] == "ev" and s["ev"] == "deactivate"]
late = [s for s in wins if s["t"] > closes[-1] + 2500] if closes else []
check("ends closed (hidden after close)", bool(closes) and not late,
      "close request never handled" if not closes else
      f"{len(late)} samples after close, last f={late[-1]['f']} open={late[-1]['open']}" if late else "")
if scenario in ("apps", "search"):
    shown = [s for s in pages if s["t"] < marks["close"] and s["f"] == 1 and s.get("op", 1) > 0.01]
    check(f"{scenario}: workspaces hidden", not shown, f"{len(shown)} visible page samples while open")

if scenario == "search":
    ss = [s for s in samples if s["k"] == "search" and s["open"] and s["query"]]
    # The view is created on the first keystroke; judge it once settled.
    check("search: view visible while open", len(ss) >= 3 and all(s["shown"] for s in ss[-3:]),
          f"last samples shown: {[s['shown'] for s in ss[-3:]]}")
    if not ss:
        check("search: results shown", False, "no search samples")
    else:
        s = ss[-1]
        check("search: Konsole is the first app", s["apps"][:1] == ["Konsole"], f"app row {s['apps']}")
        check("search: app row is laid out", not s["apps"] or (s["appRow"][2] > 0 and s["appRow"][3] > 0),
              f"app row rect {s['appRow']} for {len(s['apps'])} apps")
        boxes = [g["rect"] for g in s["groups"]] + ([s["appRow"]] if s["apps"] else [])
        overlaps = [(a, b) for i, a in enumerate(boxes) for b in boxes[i + 1:]
                    if a[0] < b[0] + b[2] and b[0] < a[0] + a[2] and a[1] < b[1] + b[3] and b[1] < a[1] + a[3]]
        check("search: sections don't overlap", not overlaps, f"{overlaps[:1]}" if overlaps else "")
        # Plugins report one by one (~20 model changes per query); re-creating
        # the items for each one made typing stall KWin for up to 0.7 s.
        check("search: results are built in batches", 1 <= s["builds"] <= s["changes"] / 2,
              f"built {s['builds']} times for {s['changes']} model changes")
        check("search: highlight starts on the first item", s["current"] == 0, f"current={s['current']}")

if scenario == "apps":
    grids = [s for s in samples if s["k"] == "grid" and s["open"]]
    check("apps: grid visible while open", len(grids) >= 3 and all(s["shown"] for s in grids[-3:]),
          f"last samples shown: {[s['shown'] for s in grids[-3:]]}")
    if not grids:
        check("apps: grid shown", False, "no grid samples")
    else:
        g = grids[-1]
        cells = g["cells"]   # [x, y, w, h, page] in grid coordinates
        check("apps: every app has a cell", g["count"] > 0 and len(cells) == g["count"],
              f"{len(cells)} cells for {g['count']} apps")
        overlaps = [(a, b) for i, a in enumerate(cells) for b in cells[i + 1:]
                    if a[4] == b[4] and a[0] < b[0] + b[2] and b[0] < a[0] + a[2]
                    and a[1] < b[1] + b[3] and b[1] < a[1] + a[3]]
        check("apps: cells on a page don't overlap", not overlaps,
              f"{len(overlaps)} overlapping pairs" if overlaps else "")
        outside = [c for c in cells if not (c[4] * g["w"] - TOL <= c[0] and
                   c[0] + c[2] <= (c[4] + 1) * g["w"] + TOL and 0 <= c[1] and c[1] + c[3] <= g["h"] + TOL)]
        check("apps: every cell inside its page", not outside,
              f"{len(outside)} cells outside, e.g. {outside[0]}" if outside else "")
        gx, gy, gw, gh = g["rect"]
        names = [p["name"] for p in g["power"]]
        check("apps: session buttons include Sleep", "Sleep" in names, f"buttons {names}")
        hit = lambda a, b: (a[0] < b[0] + b[2] and b[0] < a[0] + a[2] and a[1] < b[1] + b[3] and b[1] < a[1] + a[3])
        rects = [p["rect"] for p in g["power"]]
        cell_area = [gx, gy, gw, g["h"]]
        bad = [r for i, r in enumerate(rects) if r[2] <= 0 or r[3] <= 0
               or r[0] < gx - TOL or r[0] + r[2] > gx + gw + TOL or r[1] + r[3] > gy + gh + TOL
               or r[1] < cell_area[1] + cell_area[3] - TOL or hit(r, g["dots"])
               or any(hit(r, q) for q in rects[i + 1:])]
        check("apps: session buttons clear of apps and page dots", rects and not bad, f"{bad[:1]}")
        check("apps: grid takes clicks while shown", g["enabled"], "")
        check("apps: grid inside the screen", gx >= 0 and gy >= 0 and gx + gw <= g["sw"] + TOL
              and gy + gh <= g["sh"] + TOL, f"grid rect {g['rect']} on {g['sw']}x{g['sh']}")
        check("apps: pages tile the width",
              g["pages"] == -(-g["count"] // g["perPage"]), f"{g['pages']} pages for {g['count']} apps at {g['perPage']}/page")

if scenario == "modes":
    states = [("closed" if not s["open"] else s["mode"]) for s in samples
              if s["k"] == "ev" and s["ev"] == "state"]
    want = ["apps", "closed", "workspaces", "apps", "closed"]
    check("modes: Super / Super+A transitions", states == want, f"got {states}, want {want}")

if scenario == "afterswitch":
    opened = [s for s in wins if marks["open"] <= s["t"] < marks["close"] and s["f"] == 1]
    evs = [s["ev"] for s in samples if s["k"] == "ev"]
    check("afterswitch: Super opens the overview", bool(opened), f"{evs.count('retry-start')} start retries while the slide ran, {len(opened)} fully-open samples")
    sys.exit(0 if all(results) else 1)
if scenario == "doubletap":
    evs = [s["ev"] for s in samples if s["k"] == "ev" and s["ev"] in ("activate", "deactivate")]
    check("doubletap: both toggles arrived", evs[:2] == ["activate", "deactivate"], f"events {evs}")
    deact = next((s["t"] for s in samples if s["k"] == "ev" and s["ev"] == "deactivate"), None)
    opened = [s["f"] for s in wins if deact is not None and s["t"] >= deact]
    check("doubletap: never opens after being closed", max(opened, default=0) <= 0.05,
          f"opened to f={max(opened):.2f} after the close request" if opened else "")
    sys.exit(0 if all(results) else 1)

# 1. Closing ends exactly on the real window geometry.
finals = [s for s in wins if s["tag"] == "final" and s["page"] == s["cur"]]
if not finals:
    check("close: lands on real geometry", False, "no 'final' samples logged")
else:
    worst = max(finals, key=lambda s: max(abs(s["x"] - s["rx"]), abs(s["y"] - s["ry"]),
                                          abs(s["w"] - s["rw"]), abs(s["h"] - s["rh"])))
    err = max(abs(worst["x"] - worst["rx"]), abs(worst["y"] - worst["ry"]),
              abs(worst["w"] - worst["rw"]), abs(worst["h"] - worst["rh"]))
    check("close: lands on real geometry", err <= TOL,
          f"worst {worst['cap']!r} off by {err:.1f}px "
          f"(drawn {worst['x']},{worst['y']} {worst['w']}x{worst['h']} vs real "
          f"{worst['rx']},{worst['ry']} {worst['rw']}x{worst['rh']})")

# 2. Open and close animations move each window steadily, without overshoot.
for ph, (a, b) in {"open": ("open", open_end), "close": ("close", "end")}.items():
    if ph == "open" and scenario == "modes":
        continue  # this phase opens and closes several times on purpose
    rows = phase(wins, a, b)
    page = cur_at_close if ph == "close" else (rows[0]["cur"] if rows else None)
    worst = (0.0, 0.0, "")
    for (wid, cap), ser in by_window(rows, page).items():
        ser = [s for s in ser if s["tag"] in ("tick", "final")]
        for dim in "xywh":
            back, over = monotonic_violations([s[dim] for s in ser])
            if max(back, over) > max(worst[0], worst[1]):
                worst = (back, over, f"{cap!r}.{dim}")
    ok = worst[0] <= TOL and worst[1] <= TOL
    check(f"{ph}: smooth, no overshoot", ok,
          f"worst {worst[2]} step-back {worst[0]:.1f}px, overshoot {worst[1]:.1f}px" if worst[2] else "")

# 7. KWin's hover outline was found and restyled (guards against KWin changing
#    WindowHeapDelegate; without this the thick highlight border comes back).
if wins:
    bad = sorted({s["cap"] for s in wins if not s.get("hf")})
    check("hover frame restyled on every window", not bad, f"not found for {bad}" if bad else "")

# 3. Overlapping windows are drawn in real stacking order.
bad = []
by_t = defaultdict(list)
for s in phase(wins, "open", "end"):
    by_t[(s["t"] // 16, s["page"])].append(s)
for group in by_t.values():
    for a in group:
        for b in group:
            if a["id"] >= b["id"]:
                continue
            overlap = (a["x"] < b["x"] + b["w"] and b["x"] < a["x"] + a["w"] and
                       a["y"] < b["y"] + b["h"] and b["y"] < a["y"] + a["h"])
            # Equal z is a bug too: Qt then falls back to creation order.
            if overlap and (a["z"] - b["z"]) * (a["so"] - b["so"]) <= 0:
                bad.append((a["cap"], b["cap"]))
check("stacking order matches real order", not bad,
      f"{len(bad)} overlapping pairs mis-ordered, e.g. {bad[0]}" if bad else "")

# 4. Switching workspace slides windows sideways only.
if "switch" in marks:
    rows = phase(wins, "switch", "close")
    worst = (0.0, "")
    for (wid, cap), ser in by_window(rows).items():
        for dim in "ywh":
            vals = [s[dim] for s in ser]
            spread = max(vals) - min(vals)
            if spread > worst[0]:
                worst = (spread, f"{cap!r}.{dim}")
        back, over = monotonic_violations([s["x"] for s in ser])
        if max(back, over) > worst[0]:
            worst = (max(back, over), f"{cap!r}.x (non-monotonic)")
    moved = any(max(s["x"] for s in ser) - min(s["x"] for s in ser) > 50
                for ser in by_window(rows).values())
    check("switch: windows slide sideways, no jumps", worst[0] <= TOL and moved,
          (f"worst {worst[1]} varies {worst[0]:.1f}px" if worst[1] else "") +
          ("" if moved else "  (nothing moved: slide didn't happen)"))

# 6. Workspace card: full screen when closed, contains its window grid when open.
if scenario in WORKSPACE_SCENARIOS:
    cur_pages = [s for s in pages if s["page"] == s["cur"] and "card" in s]
    if cur_pages:
        opened = [s for s in cur_pages if s["f"] == 1]
        closing = [s for s in cur_pages if s["f"] < 0.02]
        probs = []
        for s in opened[-1:]:
            cx, cy, cw, ch = s["card"]
            if not (cx <= s["x"] and cy <= s["y"] and s["x"] + s["w"] <= cx + cw + TOL and s["y"] + s["h"] <= cy + ch + TOL):
                probs.append(f"open: grid {s['x']},{s['y']} {s['w']}x{s['h']} not inside card {s['card']}")
            if abs(cw / ch - s["sw"] / s["sh"]) > 0.01:
                probs.append(f"open: card aspect {cw/ch:.3f} != screen {s['sw']/s['sh']:.3f}")
        for s in closing[-1:]:
            if max(abs(a - b) for a, b in zip(s["card"], [0, 0, s["sw"], s["sh"]])) > TOL * 2:
                probs.append(f"closed: card {s['card']} is not the full screen")
        check("card: full screen closed, holds the grid open", not probs and opened, "; ".join(probs))
        # The thumbnail strip takes ~11% of the height; without it the card moves up.
        if opened:
            top = opened[-1]["card"][1] / opened[-1]["sh"]
            if scenario == "nostrip":
                check("nostrip: card moves up into the strip's space", top < 0.2, f"card top at {top:.0%} of the height")
            else:
                check("strip shown: card sits below it", top >= 0.2, f"card top at {top:.0%} of the height")

# 5. Neighbouring workspaces peek in at the screen edges while open.
if scenario in WORKSPACE_SCENARIOS:
    rows = [s for s in phase(pages, "open", open_end) if s["f"] == 1]
    if rows:
        last_t = max(s["t"] for s in rows)
        snap = {s["page"]: s for s in rows if s["t"] >= last_t - 40}
        cur = next(iter(snap.values()))["cur"]
        sw = next(iter(snap.values()))["sw"]
        problems, seen = [], 0
        for n in (cur - 1, cur + 1):
            if n in snap:
                p = snap[n]
                visible = max(0.0, min(p["x"] + p["w"], sw) - max(p["x"], 0.0))
                seen += 1
                if not (0 < visible <= 0.2 * sw):
                    problems.append(f"page {n} shows {visible:.0f}px of {sw}")
        if seen:
            check("open: neighbour workspaces peek in", not problems, "; ".join(problems))
        else:
            print("  SKIP  open: neighbour workspaces peek in  -- no neighbouring workspace in this scenario")

sys.exit(0 if all(results) else 1)
