#!/usr/bin/env python3
"""
Balancing simulator for GoodBoyEmpireIdle/Config/economy.json.

A line-by-line Python port of the IdleEngine formulas (Simulation.swift /
EconomyMath.swift) driven by a simple greedy "efficient player" bot. It is used
to check first-session pacing after editing the config, without Xcode:

    python3 Tools/simulate_economy.py            # 60 simulated minutes
    python3 Tools/simulate_economy.py --minutes 120
    python3 Tools/simulate_economy.py --jobs     # also model dog careers (characters.json)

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
CHARACTERS = os.path.join(HERE, "..", "GoodBoyEmpireIdle", "Config", "characters.json")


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
                "biz": {b["id"]: {"level": b["startingLevel"], "progress": 0.0}
                        for b in tc["businesses"]},
            }
        self.managers = {m["id"]: {"recruited": m["startsRecruited"], "level": 1}
                         for m in cfg["managers"]}
        self.lifetime = 0.0
        self.run = 0.0
        self.pedigree = 0
        self.active = cfg["territories"][0]["id"]
        self.ladder = None          # career ladder when --jobs is on
        self.dogs = []              # [{"xp": seconds, "rung": i, "job": business id or None}]
        self.bconf = {}
        for tc in cfg["territories"]:
            for b in tc["businesses"]:
                self.bconf[b["id"]] = (tc, b)

    # --- lookups
    def level(self, bid):
        tc, _ = self.bconf[bid]
        return self.terr[tc["id"]]["biz"][bid]["level"]

    def managed_stats(self, bid):
        """Sum of the bonuses of every recruited dog that manages this business."""
        _, b = self.bconf[bid]
        total = {"profit": 0.0, "speed": 0.0, "discount": 0.0}
        for m in self.cfg["managers"]:
            st = self.managers[m["id"]]
            if st["recruited"] and ("*" in m["manages"] or set(m["manages"]) & set(b["tags"])):
                for key in total:
                    total[key] += m["baseStats"][key] + m["perLevelStats"][key] * (st["level"] - 1)
        return total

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
        return m * (1 + self.managed_stats(bid)["profit"]) * self.job_factor(bid)

    def job_factor(self, bid):
        """Career bonus of the dog working at this business (Kennel.swift jobFactor, without skills)."""
        for d in self.dogs:
            if d["job"] == bid:
                return 1 + self.ladder[d["rung"]]["profitBonus"]
        return 1.0

    def speed(self, bid):
        _, b = self.bconf[bid]
        m = self.milestone_factor(b, self.level(bid), "speed")
        return m * (1 + self.managed_stats(bid)["speed"])

    def cost_mult(self, bid):
        d = self.managed_stats(bid)["discount"]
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
                bs["progress"] += dt / self.cycle(b["id"])
                if bs["progress"] >= 1:
                    n = math.floor(bs["progress"])
                    bs["progress"] -= n
                    self.credit(tc["id"], n * self.revenue(b["id"]))
        for d in self.dogs:
            if d["job"] is not None and self.level(d["job"]) > 0:
                d["xp"] += dt
        self.t += dt


# ---------------------------------------------------------------- bot
def staff(g, cfg, chars, tc):
    """Kennel bot: adopt into open spaces, promote, best dogs to best businesses."""
    named = sum(1 for m in cfg["managers"] if g.managers[m["id"]]["recruited"])
    def met(c):
        k, v = c["kind"], c["value"]
        if k == "lifetimeEarnings": return g.lifetime >= v
        if k == "businessesOwned": return sum(1 for b in g.terr[c["target"]]["biz"].values() if b["level"] > 0) >= v
        if k == "territoryUnlocked": return g.terr[c["target"]]["unlocked"]
        return False  # prestigeCount etc.: the bot never prestiges
    adopted = sum(1 for slot in chars["kennel"]["adoptionSlots"] if met(slot))
    while len(g.dogs) < named + adopted:
        g.dogs.append({"xp": 0.0, "rung": 0, "job": None})
    for d in g.dogs:
        while d["rung"] + 1 < len(g.ladder) and d["xp"] >= g.ladder[d["rung"] + 1]["xpRequired"]:
            d["rung"] += 1
    open_biz = sorted((b["id"] for b in tc["businesses"] if g.level(b["id"]) > 0), key=g.rate, reverse=True)
    for d in g.dogs:
        d["job"] = None
    for d, bid in zip(sorted(g.dogs, key=lambda d: -d["rung"]), open_biz):
        d["job"] = bid


def run(cfg, minutes, chars=None):
    g = Game(cfg)
    if chars:
        g.ladder = chars["careerLadder"]
    events = {}

    def mark(name):
        if name not in events:
            events[name] = g.t

    dt = 0.1
    while g.t < minutes * 60:
        g.advance(dt)

        tid = g.active
        ts = g.terr[tid]
        tc = next(t for t in cfg["territories"] if t["id"] == tid)
        if chars and int(g.t * 10) % 50 == 0:
            staff(g, cfg, chars, tc)
            for d in g.dogs:
                if d["rung"] >= 1: mark("first promotion")
                if d["rung"] >= 3: mark("first Manager")

        owned = sum(1 for b in tc["businesses"] if ts["biz"][b["id"]]["level"] > 0)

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
            for m in cfg["managers"]:
                st = g.managers[m["id"]]
                if not st["recruited"] and m["kind"] == "story":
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
                    elif kind == "recruit":
                        g.managers[target]["recruited"] = True
                        mark(f"recruit {target}")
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
    if sum(1 for m in cfg["managers"] if m["kind"] == "starter") != 1:
        problems.append("exactly one starter dog required")
    store_ids = {i["id"]: i for i in cfg["storeItems"]}
    for m in cfg["managers"]:
        if m["kind"] == "exclusive" and m["id"] not in store_ids.get(m.get("storeItemID"), {}).get("grants", {}).get("dogs", []):
            problems.append("exclusive dog without a store item: " + m["id"])
    for tstep in cfg["tutorial"]:
        if tstep["speaker"] not in {m["id"] for m in cfg["managers"]}:
            problems.append("unknown speaker " + tstep["speaker"])
    return problems


def fmt(sec):
    return f"{int(sec // 60)}m {int(sec % 60):02d}s"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--minutes", type=float, default=60)
    ap.add_argument("--config", default=CONFIG)
    ap.add_argument("--jobs", action="store_true", help="model dog careers from characters.json")
    a = ap.parse_args()
    with open(a.config) as f:
        cfg = json.load(f)
    problems = validate(cfg)
    if problems:
        print("CONFIG PROBLEMS:", *problems, sep="\n  ")
        sys.exit(1)
    print("config OK:", sum(len(t["businesses"]) for t in cfg["territories"]), "businesses,",
          len(cfg["managers"]), "dogs,", len(cfg["achievements"]), "achievements")
    chars = None
    if a.jobs:
        with open(CHARACTERS) as f:
            chars = json.load(f)
        print("modelling careers: every dog works, best dogs at the best businesses")
    g, events = run(cfg, a.minutes, chars)
    for name, t in sorted(events.items(), key=lambda kv: kv[1]):
        print(f"  {fmt(t):>9}  {name}")
    print(f"after {a.minutes:.0f} min: lifetime {g.lifetime:.3g}, "
          f"claimable {cfg['currency']['prestige']} {prestige_total(g.lifetime, cfg['prestige'])}")
    for tid, ts in g.terr.items():
        if ts["unlocked"]:
            print(f"  {tid}: " + ", ".join(f"{k}={v['level']}"
                                           for k, v in ts["biz"].items() if v["level"]))


if __name__ == "__main__":
    main()
