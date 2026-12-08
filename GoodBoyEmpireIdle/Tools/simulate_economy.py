#!/usr/bin/env python3
"""
Balancing simulator for GoodBoyEmpireIdle/Config/economy.json.

A line-by-line Python port of the IdleEngine formulas (Simulation.swift /
EconomyMath.swift) driven by a simple greedy "efficient player" bot. It is used
to check first-session pacing after editing the config, without Xcode:

    python3 Tools/simulate_economy.py            # 60 simulated minutes
    python3 Tools/simulate_economy.py --minutes 120 --taps-per-second 3

It also validates the JSON structure (same rules as EconomyConfig.validate()).
Real players are slower than the bot; treat the times as a lower bound.
"""
import argparse
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = os.path.join(HERE, "..", "GoodBoyEmpireIdle", "Config", "economy.json")


# ---------------------------------------------------------------- formulas
def cost(base, growth, owned, q):
    if q <= 0:
        return 0.0
    if abs(growth - 1) < 1e-12:
        return base * q
    return base * growth ** owned * (growth ** q - 1) / (growth - 1)


def max_affordable(base, growth, owned, money):
    if money <= 0:
        return 0
    first = base * growth ** owned
    n = math.floor(math.log(money * (growth - 1) / first + 1) / math.log(growth))
    k = max(0, int(min(n, 1_000_000)))
    for _ in range(4):
        if k > 0 and cost(base, growth, owned, k) > money:
            k -= 1
    for _ in range(4):
        if cost(base, growth, owned, k + 1) <= money:
            k += 1
    return k


def prestige_total(lifetime, p):
    if lifetime <= 0:
        return 0
    return math.floor(p["scale"] * (lifetime / p["divisor"]) ** p["exponent"])


# ---------------------------------------------------------------- model
class Game:
    def __init__(self, cfg):
        self.cfg = cfg
        self.t = 0.0
        self.terr = {}
        for tc in cfg["territories"]:
            self.terr[tc["id"]] = {
                "unlocked": "unlock" not in tc,
                "coins": tc["startingCoins"],
                "biz": {b["id"]: {"level": b["startingLevel"], "crew": False, "progress": 0.0, "running": False}
                        for b in tc["businesses"]},
            }
        self.managers = {m["id"]: {"recruited": m["startsRecruited"], "level": 1, "assign": None}
                         for m in cfg["managers"]}
        self.lifetime = 0.0
        self.run = 0.0
        self.manual_runs = 0
        self.pedigree = 0
        self.active = cfg["territories"][0]["id"]
        self.bconf = {}
        for tc in cfg["territories"]:
            for b in tc["businesses"]:
                self.bconf[b["id"]] = (tc, b)

    # --- lookups
    def level(self, bid):
        tc, _ = self.bconf[bid]
        return self.terr[tc["id"]]["biz"][bid]["level"]

    def manager_at(self, bid):
        for m in self.cfg["managers"]:
            st = self.managers[m["id"]]
            if st["recruited"] and st["assign"] == bid:
                return m, st
        return None

    def automated(self, bid):
        tc, _ = self.bconf[bid]
        return self.terr[tc["id"]]["biz"][bid]["crew"] or self.manager_at(bid) is not None

    def mstats(self, m, lvl, b):
        k = lvl - 1
        st = {key: m["baseStats"][key] + m["perLevelStats"][key] * k for key in m["baseStats"]}
        if set(m["specialtyTags"]) & set(b["tags"]):
            st = {key: v * self.cfg["specialtyBonusFactor"] for key, v in st.items()}
        return st

    def milestone_factor(self, b, lvl, kind):
        f = 1.0
        for ms in b.get("milestones") or self.cfg["milestoneSchedule"]:
            if ms["kind"] == kind and lvl >= ms["level"]:
                f *= ms["factor"]
        return f

    def global_factor(self, tid):
        tc = next(t for t in self.cfg["territories"] if t["id"] == tid)
        lo = min(self.terr[tid]["biz"][b["id"]]["level"] for b in tc["businesses"])
        f = 1.0
        for g in self.cfg["globalMilestones"]:
            if lo >= g["allBusinessesLevel"]:
                f *= g["profitFactor"]
        return f

    def profit(self, bid):
        tc, b = self.bconf[bid]
        m = self.milestone_factor(b, self.level(bid), "profit") * self.global_factor(tc["id"]) * tc["incomeMultiplier"]
        m *= 1 + self.pedigree * self.cfg["prestige"]["profitBonusPerPoint"]
        a = self.manager_at(bid)
        if a:
            m *= 1 + self.mstats(a[0], a[1]["level"], b)["profit"]
        return m

    def speed(self, bid):
        _, b = self.bconf[bid]
        m = self.milestone_factor(b, self.level(bid), "speed")
        a = self.manager_at(bid)
        if a:
            m *= 1 + self.mstats(a[0], a[1]["level"], b)["speed"]
        return m

    def cost_mult(self, bid):
        _, b = self.bconf[bid]
        a = self.manager_at(bid)
        d = self.mstats(a[0], a[1]["level"], b)["discount"] if a else 0
        return 1 - min(max(0, d), self.cfg["maxDiscount"])

    def cycle(self, bid):
        return self.bconf[bid][1]["cycleSeconds"] / self.speed(bid)

    def revenue(self, bid):
        return self.bconf[bid][1]["baseRevenue"] * self.level(bid) * self.profit(bid)

    def rate(self, bid):
        if self.level(bid) == 0:
            return 0
        return self.revenue(bid) / self.cycle(bid)

    def credit(self, tid, amount):
        self.terr[tid]["coins"] += amount
        self.lifetime += amount
        self.run += amount

    # --- tick (same rules as IdleSimulation.advance)
    def advance(self, dt):
        for tc in self.cfg["territories"]:
            ts = self.terr[tc["id"]]
            if not ts["unlocked"]:
                continue
            for b in tc["businesses"]:
                bs = ts["biz"][b["id"]]
                if bs["level"] == 0:
                    continue
                auto = self.automated(b["id"])
                if not auto and not bs["running"]:
                    continue
                c = self.cycle(b["id"])
                rev = self.revenue(b["id"])
                bs["progress"] += dt / c
                if bs["progress"] >= 1:
                    if auto:
                        n = math.floor(bs["progress"])
                        bs["progress"] -= n
                        self.credit(tc["id"], n * rev)
                    else:
                        bs["progress"] = 0
                        bs["running"] = False
                        self.credit(tc["id"], rev)
                elif auto:
                    bs["running"] = True
        self.t += dt


# ---------------------------------------------------------------- bot
def run(cfg, minutes, taps_per_second):
    g = Game(cfg)
    events = {}

    def mark(name):
        if name not in events:
            events[name] = g.t

    dt = 0.1
    tap_budget = 0.0
    crew_costs = cfg["pupCrew"]["costs"]
    while g.t < minutes * 60:
        # Player taps idle manual businesses (limited taps per second).
        tap_budget = min(tap_budget + taps_per_second * dt, 3)
        for tc in cfg["territories"]:
            ts = g.terr[tc["id"]]
            if not ts["unlocked"] or tc["id"] != g.active:
                continue
            for b in tc["businesses"]:
                bs = ts["biz"][b["id"]]
                if bs["level"] > 0 and not bs["running"] and not g.automated(b["id"]) and tap_budget >= 1:
                    bs["running"] = True
                    bs["progress"] = 0
                    g.manual_runs += 1
                    tap_budget -= 1
                    mark("first tap")
        g.advance(dt)

        tid = g.active
        ts = g.terr[tid]
        tc = next(t for t in cfg["territories"] if t["id"] == tid)

        # Tutorial-driven step: assign Diesel once two businesses are owned.
        owned = sum(1 for b in tc["businesses"] if ts["biz"][b["id"]]["level"] > 0)
        if owned >= 2 and g.managers["diesel"]["assign"] is None:
            g.managers["diesel"]["assign"] = tc["businesses"][0]["id"]
            mark("first automation (Diesel assigned)")

        # Greedy purchases: best payback first, repeated while affordable.
        for _ in range(50):
            options = []
            money = ts["coins"]
            for b in tc["businesses"]:
                bid = b["id"]
                lvl = ts["biz"][bid]["level"]
                c = cost(b["baseCost"], b["costGrowth"], lvl, 1) * g.cost_mult(bid)
                # value of one more level incl. milestone jumps
                before = g.rate(bid)
                ts["biz"][bid]["level"] += 1
                after = g.rate(bid)
                ts["biz"][bid]["level"] -= 1
                gain = max(after - before, 1e-12)
                if lvl == 0:
                    gain *= 3  # unlocking new businesses is worth more to a player
                options.append((c / gain, c, "level", bid))
                if lvl > 0 and not g.automated(bid):
                    cc = crew_costs.get(bid, b["baseCost"] * cfg["pupCrew"]["fallbackCostMultiplier"])
                    options.append((cc / max(g.rate(bid), 1e-12) * 0.5, cc, "crew", bid))
            for m in cfg["managers"]:
                st = g.managers[m["id"]]
                if not st["recruited"]:
                    rc = m.get("revealCondition")
                    visible = rc is None or (rc["kind"] == "lifetimeEarnings" and g.lifetime >= rc["value"]) \
                        or (rc["kind"] == "businessesOwned" and owned >= rc["value"]) \
                        or (rc["kind"] == "territoryUnlocked" and g.terr[rc["target"]]["unlocked"])
                    if visible:
                        options.append((0, m["recruitCostCoins"], "recruit", m["id"]))
            for t2 in cfg["territories"]:
                u = t2.get("unlock")
                if u and not g.terr[t2["id"]]["unlocked"] and u["payFromTerritory"] == tid:
                    cond = u.get("condition")
                    if cond is None or g.level(cond["target"]) >= cond["value"]:
                        options.append((0, u["costCoins"], "unlockTerritory", t2["id"]))
            options.sort(key=lambda o: o[0])
            bought = False
            for score, c, kind, target in options[:3]:
                if c <= money:
                    ts["coins"] -= c
                    if kind == "level":
                        ts["biz"][target]["level"] += 1
                        if ts["biz"][target]["level"] == 1:
                            mark(f"buy {target}")
                        lv = ts["biz"][target]["level"]
                        if target == tc["businesses"][0]["id"] and lv in (5, 10, 25):
                            mark(f"{target} level {lv}")
                    elif kind == "crew":
                        ts["biz"][target]["crew"] = True
                        mark(f"crew {target}")
                    elif kind == "recruit":
                        g.managers[target]["recruited"] = True
                        mark(f"recruit {target}")
                        best = max((b2["id"] for b2 in tc["businesses"]
                                    if ts["biz"][b2["id"]]["level"] > 0 and g.manager_at(b2["id"]) is None),
                                   key=lambda x: g.rate(x), default=None)
                        g.managers[target]["assign"] = best
                    elif kind == "unlockTerritory":
                        g.terr[target]["unlocked"] = True
                        g.active = target  # the bot moves on to the new territory
                        mark(f"unlock {target}")
                    bought = True
                    break
            if not bought:
                break

        total = prestige_total(g.lifetime, cfg["prestige"])
        if g.run >= cfg["prestige"]["minRunEarnings"] and total - g.pedigree >= 1:
            mark("prestige eligible")
        for v in (1e4, 1e6, 1e8, 1e9):
            if g.lifetime >= v:
                mark(f"lifetime {v:.0e}")
    return g, events


def validate(cfg):
    problems = []
    ids = set()
    for t in cfg["territories"]:
        for b in t["businesses"]:
            if b["id"] in ids:
                problems.append("duplicate business " + b["id"])
            ids.add(b["id"])
            if b["costGrowth"] < 1 or min(b["baseCost"], b["baseRevenue"], b["cycleSeconds"]) <= 0:
                problems.append("bad numbers " + b["id"])
    boost_ids = {b["id"] for b in cfg["boosts"]}
    for item in cfg["storeItems"]:
        bid = item["grants"].get("boostID")
        if bid and bid not in boost_ids:
            problems.append("unknown boost " + bid)
    for tstep in cfg["tutorial"]:
        if tstep["speaker"] not in {m["id"] for m in cfg["managers"]}:
            problems.append("unknown speaker " + tstep["speaker"])
    return problems


def fmt(sec):
    return f"{int(sec // 60)}m {int(sec % 60):02d}s"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--minutes", type=float, default=60)
    ap.add_argument("--taps-per-second", type=float, default=2.0)
    ap.add_argument("--config", default=CONFIG)
    a = ap.parse_args()
    with open(a.config) as f:
        cfg = json.load(f)
    problems = validate(cfg)
    if problems:
        print("CONFIG PROBLEMS:", *problems, sep="\n  ")
        sys.exit(1)
    print("config OK:", sum(len(t["businesses"]) for t in cfg["territories"]), "businesses,",
          len(cfg["managers"]), "dogs,", len(cfg["achievements"]), "achievements")
    g, events = run(cfg, a.minutes, a.taps_per_second)
    for name, t in sorted(events.items(), key=lambda kv: kv[1]):
        print(f"  {fmt(t):>9}  {name}")
    print(f"after {a.minutes:.0f} min: lifetime {g.lifetime:.3g}, "
          f"claimable {cfg['currency']['prestige']} {prestige_total(g.lifetime, cfg['prestige'])}")
    for tid, ts in g.terr.items():
        if ts["unlocked"]:
            print(f"  {tid}: " + ", ".join(f"{k}={v['level']}{'*' if g.automated(k) else ''}"
                                           for k, v in ts["biz"].items() if v["level"]))


if __name__ == "__main__":
    main()
