# Good Boy Empire: Tycoon (alternative gameplay prototype, v0.1)

An alternative rendition of Good Boy Empire built as a classic idle tycoon:
run businesses by hand, reinvest, put Diesel, Yeti and friends in charge so
everything runs itself, expand from the Backyard to Maple Street and Downtown
Dogtown, then **Bury the Bones** for permanent **Buried Treasure**.

It is a separate app (bundle id `com.example.GoodBoyEmpire.Tycoon`, home-screen
name **GBE Tycoon**, its own save folder), so it installs **next to** the original
Good Boy Empire for side-by-side comparison. The original project is untouched.

Native iOS 17+, Swift, SwiftUI. No third-party packages.

> **Build status:** this was written in a Linux environment with **no Swift
> compiler or Xcode**. It has *not* been compiled, unit-tested or run yet; see
> "What was and wasn't verified" below. Expect a first-build fix or two.

---

## 1. Open and run (Simulator)

1. You need **Xcode 16 or newer** (the project uses Xcode 16's folder-synced format).
2. Double-click `GoodBoyEmpireIdle.xcodeproj`.
3. Xcode resolves the local `IdleEngine` package automatically (it's in `Engine/IdleEngine`).
4. In the scheme bar choose **GoodBoyEmpireIdle** and an **iPhone simulator**.
5. Press **⌘R**.
6. If the build fails: Issue navigator (⌘5) → copy the first red error → send it over.

## 2. Run the engine tests

The game rules live in a Swift package with its own tests (25 tests: math,
formatting, buying, automation, offline caps and duplicate-payout protection,
clock rollback, boosts, abilities, prestige, territories, store, save safety).

- **Xcode:** File → Open… → `Engine/IdleEngine/Package.swift`, then **⌘U**.
- **Terminal:** `cd Engine/IdleEngine && swift test`

The tests load the real `economy.json`, so they also catch config mistakes.

## 3. On your own iPhone

1. Plug in the iPhone (or pair it over Wi-Fi) and trust the computer.
2. Xcode → blue project icon → target **GoodBoyEmpireIdle** → **Signing & Capabilities**.
3. Choose your **Team**, and change the bundle id to something unique, e.g. `com.yourname.gbetycoon`.
4. Select your iPhone in the scheme bar and press **⌘R**.
5. First time only: on the iPhone, Settings → General → VPN & Device Management → trust your developer certificate.
   On iOS 16+ also enable Settings → Privacy & Security → **Developer Mode**.

## 4. Two-minute play test

| Step | Do | Expect |
|---|---|---|
| 1 | Launch | Diesel greets you in the header and the guide card says to tap the Tennis Ball Stand. |
| 2 | Tap the green ball icon | The bar fills, **+1** floats up. |
| 3 | Buy levels (x1 / x10 / x25 / x100 / MAX selector) | Level 10: toast **"Profit x2"**, Diesel celebrates. |
| 4 | Open **Dig Spot Excavation** | New row; guide asks you to put Diesel in charge. |
| 5 | Tap the dashed **+** badge on the stand → Assign Diesel | The stand runs by itself (Diesel is a *specialist* there: double bonus). |
| 6 | **Dogs** tab → recruit **Yeti** | Yeti joins the header. Assign her somewhere, try her ability. |
| 7 | Hire a **Pup Crew** on another business | It automates too (no bonuses). |
| 8 | **Store** → Treat Frenzy (Watch) | A clearly labelled *DEV MOCK* ad overlay, then 2x profit for 15 minutes. |
| 9 | Settings ⚙︎ → Developer tools → Simulate 8 hours offline | "While you were away…" card, with Collect / Watch ad: collect x2. |
| 10 | Developer tools → Make Bury the Bones available → **Treasure** tab | See what resets / what you keep; bury; profit multiplier goes up. |
| 11 | Force-quit and relaunch | Everything is still there. |

## 5. Where do I change…?

Almost everything is in **`GoodBoyEmpireIdle/Config/economy.json`**. No code changes needed.

| I want to change… | In `economy.json` |
|---|---|
| Currency names (Bones, Golden Bones, Buried Treasure, "Bury the Bones") | `currency` |
| Buy-amount buttons | `buyAmounts` |
| A business's price, growth, income, cycle time, starting level, tags | `territories[].businesses[]` |
| Add a business / territory | add an entry (any SF Symbol name works as placeholder art) |
| Territory unlock price and requirement | `territories[].unlock` |
| Level milestones (x2 profit at 10, x2 speed at 25…) | `milestoneSchedule` (or a business's own `milestones`) |
| "All businesses at level X" bonuses | `globalMilestones` |
| Dogs: stats, specialties, costs, level curve, abilities | `managers[]` |
| Specialist bonus (2x) and max discount | `specialtyBonusFactor`, `maxDiscount` |
| Pup Crew prices | `pupCrew.costs` |
| Prestige formula and minimum | `prestige` |
| Offline cap, efficiency, ad doubling | `offline` |
| Boosts, store items, prices, daily limits | `boosts`, `storeItems` |
| Achievements and rewards | `achievements` |
| First-session guide text and goals | `tutorial` |

Conditions (unlocks, achievements, tutorial) all use one shape:
`{ "kind": "businessLevel", "value": 10, "target": "tennisBall" }`. Kinds are
listed in `Engine/IdleEngine/Sources/IdleEngine/EconomyConfig.swift` (`Condition.Kind`).

**After editing the economy, run the pacing simulator:**

```
python3 Tools/simulate_economy.py --minutes 90
```

It validates the JSON and prints when an efficient player hits each milestone.

## 6. Project map

```
GoodBoyEmpireIdle/
├── GoodBoyEmpireIdle.xcodeproj     app target; links the local IdleEngine package
├── GoodBoyEmpireIdle.storekit      StoreKit Testing products (optional, see Docs)
├── Engine/IdleEngine/              reusable, UI-free economy engine (Swift package)
│   ├── Sources/IdleEngine/
│   │   ├── EconomyConfig.swift     the JSON schema (territories, businesses, dogs, boosts, store…)
│   │   ├── GameState.swift         everything saved (tolerant decoding for future fields)
│   │   ├── Simulation.swift        ALL rules: ticking, buying, managers, boosts, offline, prestige
│   │   ├── EconomyMath.swift       cost / max-affordable / prestige formulas
│   │   ├── NumberFormatting.swift  1.23K … 4.56Dc … 7.89aa
│   │   └── SaveStore.swift         JSON save file: versioned, atomic, backup, corruption recovery
│   └── Tests/IdleEngineTests/
├── GoodBoyEmpireIdle/              app (Xcode syncs this folder automatically)
│   ├── App/        entry point, GameStore (loop, lifecycle, saving, actions), shims
│   ├── Config/     economy.json
│   ├── Services/   Monetization.swift (ad + purchase seams, mocks, StoreKit 2)
│   ├── UI/         Empire, Dogs, Map, Treasure, Store, Achievements, Settings, Welcome Back
│   ├── DevTools/   DEBUG-only developer panel (compiled out of Release)
│   ├── Reused/     files copied from the original Good Boy Empire project
│   └── Assets.xcassets  original Diesel/Yeti art, colors, icon (+ "TYCOON" ribbon)
├── Tools/simulate_economy.py       pacing simulator (Python port of the engine formulas)
└── Docs/DEVELOPMENT_REPORT.md      research, reuse, design, limitations, comparison, next steps
```

## 7. What was and wasn't verified

**Done in this environment (Linux, no Swift toolchain):**
- `economy.json` parsed and validated; pacing simulated with a Python port of the engine formulas (results in the report).
- Every Swift file checked by script for bracket balance (outside strings and comments); every `store.` / `sim.` / `config.` member reference checked against declarations.
- Xcode project file checked by script: every object referenced is defined, no duplicate ids, balanced structure.
- Confirmed every file is committed (the repository's `.gitignore` excludes `Debug/` and `Packages/` folders, so those names were avoided).
- App icon variant rendered and inspected.

**Not done (needs a Mac):** compiling, running the unit tests, running in the Simulator or on a device.
