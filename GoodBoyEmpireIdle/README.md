# Good Boy Empire: Tycoon (alternative gameplay prototype, v0.3)

An alternative rendition of Good Boy Empire built as an idle tycoon. Pick and
name your first dog, buy businesses that run on their own, and grow a pack of
dog managers (Diesel, Yeti and friends, plus breeds you can buy) who each boost
the businesses they manage, AdVenture Communist style. Expand from the Backyard
to Maple Street and Downtown Dogtown, then **Bury the Bones** for permanent
**Buried Treasure**.

v0.3 adds a **Kennel**: individually owned dogs (adopt any of 20 breeds and
their varieties), a shared wardrobe of 37 items with saved outfits and
collections, and careers (one dog per business, XP, promotions, skills). The
design record is **`Docs/CHARACTER_SYSTEM.md`**.

It is a separate app (bundle id `com.example.GoodBoyEmpire.Tycoon`, home-screen
name **GBE Tycoon**, its own save folder), so it installs **next to** the original
Good Boy Empire for side-by-side comparison. The original project is untouched.

Native iOS 17+, Swift, SwiftUI. No third-party packages.

> **Build status:** v0.1 compiled and ran on a Mac (Dec 8, 2026). For v0.2
> and v0.3, the **engine** package was compiled and its **50 tests passed on
> Linux (Swift 6.0.3)**. The **app** (SwiftUI) for v0.2 and v0.3 has *not*
> been compiled: that needs Xcode on a Mac. See "What was and wasn't verified".

---

## 1. Open and run (Simulator)

1. You need **Xcode 16 or newer** (the project uses Xcode 16's folder-synced format).
2. Double-click `GoodBoyEmpireIdle.xcodeproj`.
3. Xcode resolves the local `IdleEngine` package automatically (it's in `Engine/IdleEngine`).
4. In the scheme bar choose **GoodBoyEmpireIdle** and an **iPhone simulator**.
5. Press **⌘R**.
6. If the build fails: Issue navigator (⌘5) → copy the first red error → send it over.

## 2. Run the engine tests

The game rules live in a Swift package with its own tests (50 tests: math,
formatting, buying, auto-running businesses, dog managers and breeds, starter
dog naming, offline caps and duplicate-payout protection, clock rollback,
boosts, abilities, prestige, territories, store, save safety and migration,
plus the kennel: adoption, looks, wardrobe fit, outfits, seasonal items,
collections, jobs, promotions, skills, careers across prestige, v2→v3 saves,
and a check of every engine API the app uses).

- **Xcode:** File → Open… → `Engine/IdleEngine/Package.swift`, then **⌘U**.
- **Terminal:** `cd Engine/IdleEngine && swift test`

The tests load the real `economy.json` and `characters.json`, so they also catch config mistakes.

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
| 1 | Launch | **"Every empire needs a Top Dog"**: pick a breed, type a name, tap *Start the empire!* (An existing v0.1 save keeps its progress and asks this once.) |
| 2 | Watch the Tennis Ball Stand | It runs by itself; **+0.6** floats up every second. Your dog is in the header; the guide card uses their name. |
| 3 | Buy levels (x1 / x10 / x25 / x100 / MAX) | Level 10: toast **"Profit x2"**. |
| 4 | Open **Dig Spot Excavation** | It starts running immediately. Diesel's guide card appears. |
| 5 | **Dogs** tab → recruit **Diesel** (250 Bones) | Back on Empire, the stand and dig spot show his face and a bigger **+%** badge. Tap the faces to see who manages a business. |
| 6 | Open the Toy Bin, then recruit **Yeti** | Yeti boosts inventory, security and real estate. Try a dog's ability (bolt button). |
| 7 | **Dogs** tab, scroll down | *Golden Bone breeds* (Mochi, Biscuit, Duchess) and *Store exclusives* (Waffles, Teddy) with **DEV MOCK** prices. Pickles the Pug comes in the store's Pug Pals Pack. |
| 8 | Tap the pencil on your dog's card | Rename or change breed. |
| 9 | **Store** → Treat Frenzy (Watch) | A clearly labelled *DEV MOCK* ad overlay, then 2x profit for 15 minutes. |
| 10 | Settings ⚙︎ → Developer tools → Simulate 8 hours offline | "While you were away…" card, with Collect / Watch ad: collect x2. |
| 11 | Developer tools → Make Bury the Bones available → **Treasure** tab | Bury; businesses reset, your whole pack stays. |
| 12 | Force-quit and relaunch | Everything is still there. Developer tools → Reset all progress shows the dog picker again. |

**Kennel (v0.3), about five more minutes:**

| Step | Do | Expect |
|---|---|---|
| K1 | **Kennel** tab | Your dog, full body, in the grid; Diesel/Yeti appear once recruited. "Adopt" says how many spaces are open (first space: own 3 Backyard businesses). |
| K2 | Tap your dog → **Dressing Room** | Try on the free basics (tee, collar, cap…), pick color variants, save an outfit. Items that cost Golden Bones show a price; corporate items show what unlocks them. |
| K3 | Profile → **Give a job** → a business | "Trainee at …", +5% on that business (its row on Empire shows the dog). |
| K4 | Developer tools → Kennel → add career XP | **Promote** appears in the profile; the bonus goes up. |
| K5 | Developer tools → Kennel → unlock wardrobe | All non-store items owned; collections complete with toasts; titles in **Breed Book → Lookbook**. |
| K6 | Kennel → **Adopt** | Choose breed, size, coat, color, markings, eyes, personality, name. Unverified registry data is labelled as such in the **Breed Book**. |
| K7 | Diesel's profile | No "Restyle" (story dogs' looks are locked) but he can wear anything that fits. |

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
| Dogs: who they manage (`manages` tags, `"*"` = everything), stats, costs, level curve, abilities | `managers[]` |
| How a dog is unlocked: `kind` = `starter` (yours), `story` (Bones), `premium` (Golden Bones), `exclusive` (store item) | `managers[].kind`, `recruitCost…`, `storeItemID` |
| Breeds on the "pick your first dog" screen (look, blurb, suggested name) | `starterBreeds` |
| A store pack that includes a dog | `storeItems[].grants.dogs` |
| Max upgrade discount | `maxDiscount` |
| Prestige formula and minimum | `prestige` |
| Offline cap, efficiency, ad doubling | `offline` |
| Boosts, store items, prices, daily limits | `boosts`, `storeItems` |
| Achievements and rewards | `achievements` |
| First-session guide text and goals | `tutorial` |

**Character content is in `GoodBoyEmpireIdle/Config/characters.json`:** body
archetypes, coat types, colors (incl. unlockable fantasy colors), markings,
eyes, personalities, `breeds`, named dogs' looks (`templateLooks`,
`starterLooks`), wardrobe `slots` and `items`, `collections`, `rarities`,
`careerLadder` and `kennel` (adoption spaces, outfit slots, XP rules). See
`Docs/CHARACTER_SYSTEM.md` §14.

Conditions (unlocks, achievements, tutorial) all use one shape:
`{ "kind": "businessLevel", "value": 10, "target": "tennisBall" }`. Kinds are
listed in `Engine/IdleEngine/Sources/IdleEngine/EconomyConfig.swift` (`Condition.Kind`).

**After editing the economy, run the pacing simulator:**

```
python3 Tools/simulate_economy.py --minutes 90
python3 Tools/simulate_economy.py --minutes 90 --jobs   # with careers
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
│   │   ├── CharacterCatalog.swift  characters.json schema, validation, looks, BodyRig anchors
│   │   ├── KennelState.swift       saved dogs, appearance, outfits, careers
│   │   ├── Kennel.swift            kennel rules: adopt, restyle, wardrobe, outfits, jobs, promotions
│   │   ├── GameState.swift         everything saved (tolerant decoding for future fields)
│   │   ├── Simulation.swift        ALL rules: ticking, buying, managers, boosts, offline, prestige
│   │   ├── EconomyMath.swift       cost / max-affordable / prestige formulas
│   │   ├── NumberFormatting.swift  1.23K … 4.56Dc … 7.89aa
│   │   └── SaveStore.swift         JSON save file: versioned, atomic, backup, corruption recovery
│   └── Tests/IdleEngineTests/
├── GoodBoyEmpireIdle/              app (Xcode syncs this folder automatically)
│   ├── App/        entry point, GameStore (loop, lifecycle, saving, actions), shims
│   ├── Config/     economy.json, characters.json
│   ├── Services/   Monetization.swift (ad + purchase seams, mocks, StoreKit 2)
│   ├── UI/         Empire, Dogs, Map, Treasure, Store, Achievements, Settings, Welcome Back,
│   │               StarterPickerView (pick & name your dog), DogArt (code-drawn placeholder dogs),
│   │               DogFigure (layered full-body placeholder dog), KennelViews, DressingRoomView,
│   │               AdoptView, BreedBookView
│   ├── DevTools/   DEBUG-only developer panel (compiled out of Release)
│   ├── Reused/     files copied from the original Good Boy Empire project
│   └── Assets.xcassets  original Diesel/Yeti art, colors, icon (+ "TYCOON" ribbon)
├── Tools/simulate_economy.py       pacing simulator (Python port of the engine formulas)
├── Tools/rig_contact_sheet.py      draws every body archetype's attachment points
├── Docs/DEVELOPMENT_REPORT.md      research, reuse, design, limitations, comparison, next steps
└── Docs/CHARACTER_SYSTEM.md        character & customization design record (v0.3)
```

## 7. What was and wasn't verified

**v0.1 on a Mac (Dec 8, 2026):** the engine package built and 24 of 25 tests
passed (the one failure was a test bug, fixed afterwards); the app built and
launched in the iOS 27 Simulator and was played.

**v0.2, Linux:**
- `economy.json` validated; pacing simulated with the Python port of the engine (now auto-running businesses and passive dog managers). Income was scaled so progress is about 65% of v0.1's speed: efficient bot reaches 1M Bones at ~4 min, Bury the Bones at ~29 min, Maple Street at ~55 min.
- Every Swift file checked by script for bracket balance and member references.

**v0.3 (this version), Linux with Swift 6.0.3:**
- Engine package compiled; **all 50 tests passed** (the 30 v0.2 tests now also pass here).
- `characters.json` validated by the catalog validator (inside the tests).
- Pacing with careers simulated: an efficient bot is about 9% faster (Bury the Bones 29:28 → 27:00).
- Rig attachment points drawn and checked (`Docs/images/rig_contact_sheet.png`).

**Not done yet (needs the Mac):** compiling the v0.2 and v0.3 **app**,
playing it. Expect some compile fixes, most likely in the new SwiftUI views
(`DogFigure.swift`'s Canvas drawing, `KennelViews.swift`, `DressingRoomView.swift`).
