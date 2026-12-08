# Good Boy Empire: Tycoon — development report (v0.1)

## 1. Discovery

**Sources that were available**
| Source | What it held |
|---|---|
| `GoodBoyEmpire.zip` (uploaded) | The original v0.1 iOS project: SwiftUI app, 46 Swift files, XCTest target, Diesel/Yeti pose art (7 poses each), character banner, app icon, UI color set, docs, pose-cutting tool. |
| `Good_Boy_Empire_Claude_Skill_v2.1.zip` (uploaded) | Character production rules (art locks, 20-pose catalog, identity baselines for Diesel, Yeti, Astro, Mildred). No art. Identical to the installed skill. |
| Attached git repository (OpenTPW) | Unrelated (Theme Park World reimplementation). Used only as the home for this branch; nothing in it was changed. |
| Google Drive, Gmail | Searched; nothing related to Good Boy Empire. |

**Not found anywhere:** audio/sound effects, monetization/StoreKit code, ad SDKs,
App Store Connect product definitions, cloud save, a real logo/wordmark, art for
Astro or Mildred, yard/building art (the original draws these in code).

**Reference game research (Trash Tycoon: Idle Trampire).** The App Store listing
was read directly; I found no detailed critic review or playthrough, so findings
are from the listing, version history and user reviews:
- Loop: tap trash → earn → upgrade buildings → hire "neighbours" who automate buildings → new regions → prestige ("The Great Wash") for permanent "Street Cred".
- Currencies: soft cash, premium "Golden Toilet Paper", prestige "Street Cred"; a per-region currency is implied ("lizard bucks").
- Offline play; rewarded ads for "big boosts"; "no forced purchases, no paywalls".
- IAP list: Ad Free $10.49, Forced Ad Free $1.29, timed profit/speed boosts (3 and 7 days, $0.99–$2.99), premium packs $6.49 / $12.99 / $25.99.
- Retention: events with reward tracks and vault keys, new worlds added in updates.
- User complaints worth designing against: progress lost on reinstall (no cloud save), "no ads" purchase that still limits ad-boost uses, high prices, finishing a region gives no carry-over reward, a confusing currency exchange.

What makes the genre work (and what this prototype copies *structurally*, not visually):
a short first loop (tap → buy → tap faster), visible multipliers (milestones), the
"I don't have to tap any more" moment (managers), parallel goals (next business,
next milestone, next manager, next region), a prestige that converts lost progress
into a visible permanent number, offline earnings as the reason to come back,
and optional ads that feel like gifts.

## 2. Adaptation: what was reused

| From the original | How it is used here |
|---|---|
| Diesel & Yeti pose art (14 PNGs), `dogs_hero` banner | Header mascots that react, tutorial speaker, Dogs tab, manager avatars, Welcome Back, Treasure screen. Unchanged files. |
| App icon | Same art with a "TYCOON" ribbon so the two apps are distinguishable on a home screen. |
| UI colors (Cream, Card, Ink, DieselOrange, YetiBlue, BoneGold, Leaf, light + dark) | Unchanged; whole UI uses them. |
| `Theme.swift`, `Components.swift` (BoneIcon, ResourceDisplay, ChunkyButtonStyle, PriceButton, GameProgressBar, LockedCard, SpeechBubble, badges) | Copied; only change is rarity keyed by string. |
| `DogPose.swift`, `DogSpriteView.swift` (pose fallback chain, PoseLibrary) | Unchanged. Dropping e.g. `diesel_dig.png` into the asset catalog upgrades both apps. |
| `DogReactions.swift` (all the dog lines) | Unchanged; the store fires the same triggers (purchase, milestone, welcome back…). |
| `HapticsService.swift`, `BigNumber.swift` | Unchanged. |
| SaveManager design (versioned envelope, migrations, atomic write, backup, quarantine of corrupt saves) | Re-implemented inside the engine as `FileSaveStore`, plus a generation guard. |
| GameStore pattern (store owns loop, real elapsed time, activate/suspend) | Same pattern. |
| Yard producers (Tennis Ball → Treat Fountain), their order, flavor text and "crew" dog | Became the 8 Backyard businesses; each producer's crew dog became that business's specialist. |
| Character records (Diesel he/him, Yeti she/her, Astro, Mildred baselines) | Manager descriptions. Astro and Mildred use the original's paw-print stand-in and an "Art pending" tag; no new characters were invented. |

**Deliberately not reused:** the backyard scene, yard decorations, treasures/shiny
spots and empire ranks are tied to the original's single-screen design. They're
kept in the original for comparison and are good candidates for later (see §8).

## 3. Newly created

- **IdleEngine** Swift package (reusable for other Catch-All Creations idle games): config schema, state, rules, formulas, formatting, save store, 25 unit tests.
- **economy.json**: 3 territories, 19 businesses, 4 dogs, Pup Crew, 11 level milestones, 4 global milestones, 4 boosts, 9 store items, 14 achievements, 7 guide steps.
- App: GameStore, monetization seams (mock ads, mock purchases, StoreKit 2 purchases, "unavailable" ads for Release), 5-tab UI + sheets, DEBUG developer panel.
- Business art is **SF Symbol placeholders** on colored tiles (no business artwork existed).
- `Tools/simulate_economy.py` (pacing simulator), `GoodBoyEmpireIdle.storekit` (StoreKit Testing products).

## 4. Implemented gameplay

| System | Status | Notes |
|---|---|---|
| Manual production | Functional (code complete) | Tap the business icon to run one cycle; pays out at the end with a floating "+X". |
| Buying / upgrading | Functional | x1, x10, x25, x100, MAX; exact geometric cost; affordability shown on every button. |
| Milestones | Functional | Per-business (profit/speed) + territory-wide "every business at level N". |
| Dog managers | Functional | Recruit, level up (20 levels), assign/move/bench, specialist double bonus, active abilities with cooldowns. |
| Pup Crew automation | Functional | Generic automation for any business (no bonuses), so 4 dogs don't cap automation. |
| Territories | Functional | Backyard → Maple Street → Downtown Dogtown; each has its own Bones; all keep earning while you're elsewhere. |
| Prestige "Bury the Bones" | Functional | Buried Treasure = floor(4·√(lifetime / 4M)); +2% profit each; resets coins, levels, crews; keeps dogs (with jobs), territories, Golden Bones, boosts, purchases, achievements. |
| Offline earnings | Functional | Cap 3h base (+dog bonuses, +purchase), 50% efficiency, x2 with rewarded ad (always x2 with No Ads). Boost/ability expiry is respected during the absence. |
| Boosts | Functional | Ad boosts (Treat Frenzy x2 profit, Zoomie Juice x2 speed, daily limits, stack caps) and Golden Bone boosts. |
| Time warps | Functional | Free daily "Power Nap" (ad) and Golden Bone warps. |
| Achievements | Functional | 14, Golden Bone rewards, progress bars, claim from the trophy sheet. |
| First-session guide | Functional | 7 steps that complete by doing (not by reading), with focus highlights and auto-scroll. |
| Save / load | Functional | Atomic JSON, backup, corruption recovery, migration hook, generation guard, autosave every 10s + after every purchase + on background. |
| Rewarded ads | **Simulated (DEV MOCK)** | 1.5s labelled overlay in Debug. Release has no ad network, so ad rewards are disabled. |
| In-app purchases | **Simulated in Debug / real StoreKit 2 code path in Release** | StoreKit path not tested; products do not exist in App Store Connect. |
| Cloud save | Not implemented | Seam ready (`SaveStore` protocol; state has deviceID, updatedAt, saveGeneration). |
| Sound | Not implemented | None existed in the original either. |
| Live events | Not implemented | Out of scope for v0.1. |

"Functional" means the code is written end to end. **None of it has been compiled or run yet.**

## 5. The economic configuration system

- **One JSON file** describes the whole economy; `EconomyConfig.load` validates it (duplicate ids, non-positive numbers, unknown boost references) and the app refuses to start on a broken file, so mistakes surface immediately.
- **Formulas** (`EconomyMath`): cost of n levels = `base · g^owned · (gⁿ − 1)/(g − 1)`; MAX buys use the closed-form inverse with floating-point correction; prestige = `floor(scale · (lifetime/divisor)^exponent)` with an exact inverse for "next point at…".
- **Multipliers** (`Simulation`): profit = milestones × territory milestones × territory multiplier × (1 + 2%·Treasure) × permanent purchases × active boosts × abilities × (1 + dog profit); speed and cost discounts work the same way. Every modifier comes from config.
- **One condition language** for unlocks, reveals, achievements and tutorial goals.
- **Stateless rules:** `IdleSimulation` takes the state as a parameter, so live play, offline catch-up, time warps, tests and the balance simulator all use the same rules.
- **Pacing (Python simulator, efficient bot tapping 2×/s):** first tap 0:00 → stand Lv 5 at 0:12 → second business 0:27 → Diesel automates 0:28 → Yeti recruited 0:40 → 1M lifetime 2:32 → Bury the Bones available 20:28 (≈20 Treasure = +40%) → Maple Street 33:26 → 1B lifetime 64:38. Real players will be slower; the simulator doesn't use abilities or boosts.

## 6. Known limitations and open issues

1. **App not yet compiled.** The IdleEngine package builds on macOS (Dec 8, 2026): 24 of 25 tests passed; the one failure was a test that forgot Yeti's reveal condition and has been fixed (re-run pending). The iOS app target has not been built yet. Expect small compile fixes on its first build; the riskiest spots are SwiftUI type-checking in large view bodies and Swift 6 concurrency warnings.
2. The Xcode project uses the Xcode 16 synchronized-folder format (objectVersion 77); older Xcode versions can't open it.
3. Engine tests aren't wired into the app scheme's ⌘U; run them from the package (README §2).
4. Business art is placeholder SF Symbols; Astro and Mildred have no art.
5. Economy balance beyond the first hour (Maple Street late game, Downtown, second and later prestige runs) is a first pass only.
6. The UI re-renders 10×/s from one observable state; fine for 8 rows, but should be profiled on an older device.
7. No sound, no cloud save, no analytics, no notifications ("your dogs filled the offline cap").
8. StoreKit product ids are placeholders (`com.example.gbeidle.*`).

## 7. Comparison with the original v0.1

| | Original Good Boy Empire | Tycoon prototype |
|---|---|---|
| Core fantasy | Two dogs turning a scruffy backyard into an empire | Two dogs building a business empire from the backyard outward |
| Main screen | Living backyard scene; dogs wander, react, nap | Vertical business list; dogs react in the header |
| Income | Tap to dig + continuous per-second producers | Cycle-based businesses: manual taps, then automation |
| Dogs' role | Personality and flavor; abilities are upgrades | Economic actors: managers with stats, specialties, levels, abilities |
| Progression | Producers, upgrades, yard improvements, ranks, treasures | Levels, milestones, managers, crews, territories, prestige |
| Long term | Ends when everything is bought (~1h) | Prestige loop + 3 territories + achievements |
| Monetization | None (by design) | Seams + mocks: rewarded ads, boosts, warps, packs, no-ads |
| Config | Swift catalogs per content type | One JSON economy + reusable engine package |
| Strength | Charm, a world to look at, low pressure | Clear goals, satisfying numbers, comes back to a payout |
| Weakness | Thin long-term loop | Less "place", more spreadsheet; needs business art and motion |

The two are complementary. The strongest product is probably the original's
backyard as the home screen and identity, with the Tycoon economy underneath.

## 8. Recommended next steps

1. Build on a Mac: fix any compile errors, run the 25 engine tests, play the 2-minute test (README §4) on a device.
2. Run a short playtest with 3–5 people. Record when they first automate and when (if) they bury; retune `economy.json` with the simulator.
3. Commission business tile art (19 icons) and Astro/Mildred art through the character pipeline; add Diesel/Yeti `work`, `celebrate`, `dig` poses.
4. Bring back the original's charm: the backyard scene as the Backyard territory header, treasures/shiny spots as an active-play bonus, yard improvements as territory-wide upgrades.
5. Add sound and haptic patterns for payouts and milestones.
6. Cloud save (CloudKit or iCloud key-value store) using the existing `SaveStore` seam and save metadata; this directly addresses the reference game's biggest complaint.
7. Choose an ad network and implement `RewardedAdProvider`; create App Store Connect products matching `economy.json`.
8. Later: events with reward tracks, a "dog collection" with more breeds and rarities, local notifications when the offline cap is full.
