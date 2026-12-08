# Good Boy Empire: Tycoon — Character Collection & Customization System

Design record for v0.3 (December 2026). It covers the assessment, the
architecture, the data model, the breed database, the asset pipeline, the
phased plan and the decision log, so future sessions and agents can
continue consistently.

**Build status (read this first).**
- The engine (`Engine/IdleEngine`) was compiled and its 50 unit tests passed on Linux with Swift 6.0.3. That run included the 30 v0.2 tests, 19 kennel tests and 1 public-API check.
- The SwiftUI app was **not** compiled: SwiftUI only builds on macOS with Xcode, and none was available in this session.
- Nothing in this document has been seen running on a device or in a simulator.

---

## 0. What exists now

| Area | Status |
|---|---|
| Individually owned dogs (name, breed, variety, look, personality, favorite) | **Functional** (engine tested; UI uncompiled) |
| Adoption, limited by kennel space that grows with progress | **Functional** |
| 20-breed catalog with registry fields, varieties, colors, markings | **Functional data; registry facts unverified** |
| Layered full-body renderer (body archetype + coat + markings + items) | **Placeholder vector art**, drawn in code |
| Wardrobe: 37 items, 8 slots, color variants, fit rules | **Functional**; art is placeholder vector shapes |
| Buying items with Golden Bones, unlocks by progress, seasonal claims | **Functional** |
| Collections with reward titles and items | **Functional** (9 released, 5 planned) |
| Saved outfits (3 free slots per dog) | **Functional** |
| Jobs, career XP, promotions (7 rungs), skills, work history | **Functional** |
| Kennel tab, dog profile, Dressing Room, Adopt/Restyle, Breed Book, Lookbook | **Functional UI** (uncompiled) |
| Runway (show-off mode) and Vault (premium cosmetics store) | **Not built**: specified in §8 |
| Premium cosmetic purchases | **Not built**: one example item is marked "Planned", not for sale |
| Real raster character art for new breeds and items | **Not made**: production guide and prompt templates in §7 |
| Full AKC/UKC database (all breeds, verified) | **Not done**: Phase 3 (§8) |

---

## 1. Assessment of the existing project

**What already existed (v0.2) and was reused:**

| Existing piece | Reused as |
|---|---|
| `managers` in economy.json (starter, story, premium, exclusive dogs) | "Named dog templates". Their passive manager boosts are untouched. Each recruited one now also gets an individual `DogCharacter` (`templateID`). |
| `starterBreeds` + `StarterDog` (pick & name your first dog) | Kept. Each starter breed maps to a full look in `characters.json` (`starterLooks`). The picker now previews the full body. |
| `DrawnDogHead` (code-drawn face from a `ManagerPortrait`) | Reused as the **head layer** of the new full-body renderer. `ResolvedLook.portrait` converts any appearance into the portrait it already understands. |
| `Condition {kind, value, target}` | Reused for every unlock: adoption spaces, item unlocks, fantasy colors, achievements. Five new kinds added. |
| Save envelope + migrations + tolerant decoding | Schema 3 with a 2→3 migration; the kennel is rebuilt from the starter and recruited dogs on load. |
| Achievements, Golden Bones, StoreKit/mocks | Five new achievements; items priced in Golden Bones; no new currency. |
| Python balancing simulator | Gains `--jobs` to measure the effect of careers on pacing. |
| Diesel and Yeti sprite art (7 poses each) | Still used in the header, tutorial and manager cards. Full-body customization uses the vector renderer for every dog, including these two (see §10). |
| `dog-game-character-creator` skill (art locks v2.1, 20-pose catalog, naming, QA states) | Basis of the asset production guide (§7). |

**What did not fit and had to change:**
- Dogs were config entries, not individuals: you could not own two Golden Retrievers. That needed a new save-state concept (`DogCharacter`) instead of more config.
- Art is per named dog and per pose. That cannot scale to breeds × varieties × colors × outfits, so a layered approach was required.
- Breed was a single string with no data behind it.

---

## 2. Critical evaluation of the requirements

Where I followed the spec, simplified it, or deliberately deferred something:

1. **"All AKC and UKC breeds, verified" is a research project, not a feature.**
   - The AKC recognizes roughly 200 breeds and the UKC over 300 (both counts approximate, to be checked); many overlap under different names.
   - Writing and verifying ~400 records, each with a characteristics paragraph, is weeks of careful work.
   - Registry text is also copyrighted, so descriptions must be our own words.
   - *Done now:* the structure, 20 breeds, a verification status per breed, and a UI that labels unverified data honestly.
   - *Recommended:* verify in batches (§5.3). Draw a new breed only when it is actually used, since most breeds can share archetype art.
2. **14 "body archetypes" mixed two concepts.**
   - "Corded coat" and "long flowing coat" are coats, not bodies: a corded Puli and a corded Poodle have different bodies.
   - I implemented **12 body archetypes plus 9 coat types** as independent layers. That is fewer assets and more combinations.
3. **Art per archetype is still too much for clothing.**
   - 12 archetypes × 40 items × N poses would be the biggest cost in the project.
   - Recommendation: clothing art per **fit group** (5 groups, §6), plus scale-only items (hats, glasses, held items) that need one drawing.
4. **Two progression tracks per dog (Bones training for managers + careers) is complexity worth questioning.**
   - I kept both because they do different jobs. Manager training is a Bones sink and an area-wide boost; careers are time-based and per business, and they make every dog matter.
   - They are presented separately in the profile. If playtests show confusion, merge them later. One option: career rung replaces manager level as the boost multiplier.
5. **Rarity tiers on everything** add little.
   - Rarity is on wardrobe items only (visual frame and collection value), never on breeds, and never tied to power.
6. **Seven separate interfaces** (Kennel, Breed Book, Lookbook, Wardrobe, Dressing Room, Runway, Vault) would fragment a small game. Consolidated into:
   - **Kennel** (tab): the dog grid, Adopt and Breed Book.
   - **Dog profile**: career, job and manager boost.
   - **Dressing Room**: wardrobe and saved outfits (the "Wardrobe" is the shared inventory inside it).
   - **Breed Book**: with a **Lookbook** page for collections and titles.
   - Runway (share/show-off) and Vault (premium store) are deferred until there is real art worth showing and a decision on cosmetic monetization.
7. **Breed must not change gameplay.** Done: breeds have no stats at all. The only per-dog gameplay effect is the career bonus at the one business the dog works at, and that depends on time worked, not breed.
8. **"First dog stays meaningful all game."**
   - The starter keeps its manage-everything boost.
   - Careers never reset, not even on prestige, so the first dog is usually the most senior employee.
   - Nothing becomes obsolete: every dog's ceiling is the same.
9. **Harmful traits.**
   - Double merle / double dapple, AKC-disqualified "fad" colors, extreme brachycephaly and the "exotic" bully type are left out.
   - Each omission is noted in the breed's verification notes.
   - Flat-faced breeds are drawn with a moderate muzzle.
10. **Monetization conflict already in v0.2 (decision needed, see §12).**
    - Store-exclusive dogs (Pickles, Waffles, Teddy) give real economic boosts.
    - That contradicts this spec's "keep purchased cosmetic items separate from economic advantages".
11. **Performance.**
    - The game publishes state 10×/second and the whole UI re-evaluates. Dog figures are cheap `Canvas` drawings and `DogFigure` is `Equatable`, so unchanged dogs are not redrawn.
    - Larger kennels (50+ dogs) should split the store into smaller observable pieces. Noted as a risk.

---

## 3. Architecture

```
economy.json ──► EconomyConfig ─┐
                                 ├─► IdleSimulation (all rules, pure functions over GameState)
characters.json ► CharacterCatalog ┘        │   ├─ Simulation.swift  (economy; calls jobFactor, career XP)
                                            │   └─ Kennel.swift      (adoption, looks, wardrobe, outfits, careers)
GameState (save) ── kennel: KennelState ────┘
                        └─ dogs: [DogCharacter] (appearance, equipped, outfits, job, career, history)

App: GameStore (owns state, loop, saving) ─► SwiftUI views
     DogFigure renders ResolvedLook + BodyRig + worn items (placeholder vector)
```

- **Separate content file.** Character content lives in `characters.json`, not `economy.json`. Artists and writers can extend it without touching balance numbers, and it can later be split per breed.
- **Engine stays presentation-free.**
  - `CharacterCatalog.resolve(appearance) -> ResolvedLook` produces a renderer-agnostic description: archetype, size scale, coat render style, colors, marking style, ears, tail.
  - `BodyRig(archetype)` derives every attachment point from the archetype's proportions with one function.
  - The vector renderer, a future sprite renderer, the asset manifests and the tests all share that function.
- **Optional catalog.** `IdleSimulation(config:catalog:)` defaults to `.empty`, so every kennel rule turns into a no-op. Economy-only tests, tools and other games built on IdleEngine are unaffected (tested).

### 3.1 Rendering decision

| Approach | Pros | Cons | Verdict |
|---|---|---|---|
| Full illustration per dog/outfit | Best-looking | Combinatorial explosion | Only for hero art (marketing, named dogs' poses) |
| **Layered 2D raster sprites** (base body per archetype × pose, tint masks for coat/markings, clothing overlays per fit group × pose, anchor manifest) | Matches the existing PNG pipeline and art style; cheap at runtime; asset count is additive, not multiplicative | Needs a disciplined pipeline (§7); tinting needs grayscale + mask authoring | **Recommended for final art** |
| Sprite atlases | Fewer draw calls, smaller bundle | Build tooling; SpriteKit or manual slicing | Later optimization of the layered approach |
| Skeletal (Spine, Rive) | Smooth animation, one rig many skins | Third-party runtime (project has no dependencies by policy); learning curve; license | Rejected for now; revisit if animation becomes central |
| **Vector shapes in code** (SwiftUI `Canvas`) | Zero assets, instant iteration, infinitely recolorable | Less charming than illustrated art | **Used now as the placeholder** and to prove the data model |

The renderer contract is the same either way: a list of layers ordered by
the numbers in §6.2, each placed at a `BodyRig` anchor. Switching to raster
art means replacing `FigurePainter`'s shapes with `Image` layers; the engine
and content do not change.

---

## 4. Data model

Vocabulary is kept distinct on purpose:

| Term | Type | Where | Meaning |
|---|---|---|---|
| Breed | `BreedRecord` | characters.json | A registry breed or a non-registry type (Mixed Breed, Goldendoodle) |
| Variety | `SizeVariety`, `CoatVariety` | characters.json | A recognized size or coat form (Toy/Mini/Standard; smooth/long/wire) |
| Archetype | `BodyArchetype` | characters.json | A shared body template with proportions |
| Appearance | `DogAppearance` | save | One dog's natural look: breed, size, coat, color, marking (+ color), eyes, optional ears/tail |
| Character | `DogCharacter` | save | One owned dog: name, appearance, personality, equipped items, outfits, job, career, skills, history, favorite |
| Outfit | `Outfit` | save | A named set of `slot → EquippedItem` |
| Item | `WardrobeItem` | characters.json | A wearable with slot, style, colors, rarity, collection, acquisition, fit rules |

**DogCharacter fields:**
- `id`, `name`, `templateID?` (named dog from economy.json), `appearance`, `personalityID`.
- `equipped [slot: EquippedItem{itemID, colorIndex}]` and `outfits [Outfit]`.
- `job: BusinessRef?`, `careerRung`, `xp` (seconds worked, never reset), `skills [tag: xp]`.
- `history [CareerEntry{business, startedAt, endedAt, startRung, endRung, xpEarned}]`, capped at 30 entries.
- `acquiredAt`, `favorite`.

**KennelState fields:**
- `dogs`, `nextSerial`, `ownedItems` (the shared wardrobe).
- `discoveredBreeds`, `completedCollections`, `titles`, `activeTitle`.
- `extraOutfitPresets` (hook for a future purchase; always 0 now).

**WardrobeItem fields:**
- `id`, `name`, `description`, `slot`, `category`, `style` (render key and art family), `collection?`, `rarity`.
- `compatibleArchetypes` (`["*"]` or a list) and `colors [hex]`.
- `acquisition {kind: free | unlock | goldenBones | collectionReward | event | store, price?, condition?}`.
- `seasonal {start month/day, end month/day}?`, `animations [pose ids]`, `assetKey`, `animated?`, `layer?`.

**Rules summary (Kennel.swift):**
- **Adopting** is free. Spaces open by `kennel.adoptionSlots` conditions (8 spaces, from "own 3 Backyard businesses" to "bury the bones 3 times"). Named dogs never use a space.
- **Looks** must use options the breed allows. Fantasy colors work on any breed once unlocked. The starter and adopted dogs can be restyled; story dogs' natural look is locked (art identity lock), but anyone can wear anything that fits.
- **Wardrobe** items are owned once and shared by every dog. Equipping requires ownership and a fitting archetype. Free items are granted automatically, and unlock items are granted when their condition is met. Golden Bone items are bought; event items are claimed in season; store items are never obtainable in this build.
- **Collections:** owning every item of a released collection grants its title and reward item once.
- **Careers:**
  - One dog per business.
  - A working dog earns 1 XP per second while the business is open (50% rate offline), plus the same XP in each of the business's tag skills.
  - Promotion is a tap once XP passes the next rung.
  - Bonus = rung bonus + 2% per skill level (max 10) in the business's tags.
  - Careers and jobs survive prestige; XP pauses while the business is closed.

| Rung | Title | XP needed (time worked) | Profit at the job |
|---|---|---|---|
| 0 | Trainee | 0 | +5% |
| 1 | Associate | 10 min | +10% |
| 2 | Supervisor | 45 min | +15% |
| 3 | Manager | 2 h | +25% |
| 4 | Director | 6 h | +40% |
| 5 | Executive | 16 h | +60% |
| 6 | Chairdog | 40 h | +100% |

**Pacing impact** (`python3 Tools/simulate_economy.py --jobs`, perfect bot that staffs the best businesses instantly):
- Prestige-eligible 29:28 → 27:00.
- Maple Street 54:40 → 48:46.
- An initial ladder with double the bonuses made it ~15% faster, so the bonuses were halved.
- Real players will be slower than the bot.

---

## 5. Breed database

### 5.1 Record structure (characters.json → `breeds[]`)

```json
{
  "id": "dachshund", "name": "Dachshund", "alternateNames": ["Teckel", "Doxie"],
  "akc": { "status": "recognized", "group": "Hound" },
  "ukc": { "status": "recognized", "group": "Scenthound" },
  "otherRegistries": [],
  "origin": "Germany", "historicalPurpose": "Hunting badgers and other burrowing animals",
  "characteristics": "Our own words, 1-2 sentences.", "temperament": ["curious", "friendly", "spunky"],
  "sizeClass": "small", "archetype": "longBodied", "headShape": "long", "muzzle": "long",
  "ears": "drop", "earOptions": null, "tail": "straight",
  "sizeVarieties": [{ "id": "standard", "name": "Standard", "sizeScale": 0.42 }, { "id": "miniature", "name": "Miniature", "sizeScale": 0.32 }],
  "coatVarieties": [{ "id": "smooth", "name": "Smooth", "coatType": "smooth" }, ...],
  "colors": ["red", "cream", ...], "markings": ["solid", "tanPoints", "merle", ...],
  "markingColors": ["tan", "cream", "silver", "black"], "eyeColors": ["darkBrown", "brown", "amber"],
  "availability": "shelter", "availabilityNote": null,
  "verification": { "status": "unverified", "sources": ["https://www.akc.org/dog-breeds/dachshund/", "https://www.ukcdogs.com/dachshund"], "notes": "..." },
  "assets": { "status": "vectorPlaceholder", "spriteSet": null }
}
```

- `status` values: `recognized`, `fss` (AKC Foundation Stock Service), `miscellaneous`, `notRecognized`.
- `availability: "template"` means the breed only comes with a named dog (Pug → Pickles, French Bulldog → Waffles, Goldendoodle → Teddy). This keeps your v0.2 decision that some popular and designer breeds are paid.

### 5.2 What is in this build

| Group | Breeds |
|---|---|
| The 8 prototype breeds | American Bully (Pocket/Standard/Classic/XL, ABKC varieties), Golden Retriever, Chihuahua (smooth/long), Dachshund (standard/mini × smooth/long/wire), German Shepherd Dog (double/long), Pomeranian, Australian Cattle Dog, Greyhound |
| Starter breeds | Labrador Retriever, Beagle (13"/15"), Pembroke Welsh Corgi, Siberian Husky, Border Collie (rough/smooth), Mixed Breed (small/medium/large/long-and-low, five coats) |
| Named-dog breeds | Shiba Inu, Bernese Mountain Dog, Poodle (Toy/Mini/Standard × curly/corded), Pug, French Bulldog, Goldendoodle |

- Every registry fact was written from general knowledge and is marked **unverified**, with the AKC/UKC page URLs to check.
- Group placements I'm least sure of are flagged in notes: Pomeranian's and Poodle's UKC groups, and the cream colour in Shiba and Golden.

### 5.3 Verification workflow (Phase 3)

1. Open the breed's AKC and UKC pages (URLs in `verification.sources`).
2. Correct `akc`, `ukc`, `colors`, `markings` and varieties. Note disqualifications in `verification.notes` and leave those options out.
3. Set `verification.status = "verified"` and `checkedOn = "YYYY-MM-DD"`.
4. Never paste registry text: rewrite `characteristics` in our own words.
5. Run `swift test`. The catalog validator rejects unknown ids, fantasy colors as breed colors and empty option lists.

For ~400 breeds, split the file: `Config/breeds/<group>.json` merged at load. That needs a small loader change; the decoding structures stay the same.

---

## 6. Asset compatibility matrix

### 6.1 Archetypes, fit groups and slots

| Fit group (clothing art) | Archetypes |
|---|---|
| **Tiny** | smallDelicate, smallFluffy |
| **Low** | longBodied, smallSturdy, compactMuscular |
| **Medium** | mediumAthletic, mediumRugged, athleticMuscular |
| **Large** | largeAthletic, largeFluffy, giantHeavy |
| **Tall** | tallSlender |

| Slot (anchor) | Art needed per item | Coat interactions |
|---|---|---|
| Head (`head`) | 1, scaled to head size | Fluffy/curly heads: draw hats slightly higher (offset in manifest) |
| Eyes (`eyes`) | 1, scaled | none |
| Neck (`neck`) | 2: Tiny/Low and Medium/Large/Tall | Fluffy/long coats hide most collars; acceptable |
| Body (`torso`) | 5, one per fit group | Fluffy and corded coats: draw over the coat; tie jacket width to body box |
| Back (`back`) | 5 for capes and packs; wings 1, scaled | Capes behind body (layer 25), packs on top (45) |
| Feet (`paws`) | 1 per paw, scaled by leg width | Long coats cover the boot tops |
| Held (`mouth`) | 1 | none |
| Effect (`torso`) | 1 | none |

**Current fit restrictions in content:**
- Jetpack: everything except Tiny ("too heavy for the tiniest pups").
- Leather Jacket: everything except smallFluffy.
- Every other item fits all archetypes.

The rule and its UI message ("Doesn't fit a small fluffy build") are data-driven.

### 6.2 Layer order (renderer and future sprites)

| Layer | Content |
|---|---|
| 10 | Tail |
| 20 | Far legs |
| 25 | Behind-body items (capes, wings) |
| 30 | Body |
| 31 | Coat silhouette (fluff, feathering, cords) |
| 32 | Near legs |
| 34 | Markings |
| 35 | Feet items |
| 40 | Body clothing |
| 45 | Back items (packs) |
| 50 | Neck items |
| **55** | **Head** |
| 57 | Beard (wire coats) |
| 60 | Head items |
| 70 | Eyewear |
| 80 | Held items |
| 90 | Effects |

An item can override its slot's layer with `layer`.

### 6.3 Attachment points

`Tools/rig_contact_sheet.py` draws every archetype's rig and anchors (red dots) to `Docs/images/rig_contact_sheet.png`, using the same math as `BodyRig`. The anchors are: head top, eyes, neck (under the chin), torso, back, front/rear legs, paws, tail and mouth.

![Rig contact sheet](images/rig_contact_sheet.png)

---

## 7. Asset production guide

This builds on the `dog-game-character-creator` skill (art locks v2.1) and keeps its rules: recognition beats cuteness, transparent PNGs, no baked shadows or text, versioned files, and no asset marked approved without explicit approval.

**Standards for layered sprites (Phase 4):**
- **Canvas:** square 1024×1024 PNG with alpha. The dog faces right and stands on y = 0.93 × canvas height, the same normalized space as `BodyRig`, so anchors map directly to pixels. *(The existing Diesel/Yeti sprites are 367×425 and 335×428, not square; see §10.)*
- **Camera:** side view with a 3/4-turned head (as the placeholder), near-orthographic, consistent across poses. This is a deliberate exception to the 30° world-asset camera; record it in ART_LOCKS as the "character customization camera".
- **Proportions:** one master rig per archetype; breeds adjust head, ears, tail and coat layers, not the body box.
- **Colors and markings:**
  - Base body and coat layers are painted in **neutral grayscale with lighting**.
  - Coat color is applied at runtime by multiply/tint.
  - Markings are separate grayscale masks tinted with the marking color.
  - Eyes are a separate small layer.
  - One body drawing can then cover every color in the palette.
- **Palettes:** `coatColors` and `eyeColors` in characters.json are the only allowed colors; fantasy colors are flagged.
- **Lighting:** soft top-left key light, no cast shadow (the game adds a contact shadow).
- **Layer order:** §6.2. Every layer file for a pose shares the same canvas and origin, so they stack without offsets.
- **Animation states:** start with `idle`, `sit`, `walk` and `happy` for customization; the 20-pose catalog stays the target for named dogs. Items list the poses they support in `animations`.
- **Naming:**
  - Base and coat: `body_<archetype>_<pose>_v1_0.png`, `coat_<coatType>_<archetype>_<pose>_v1_0.png`, `mark_<marking>_<archetype>_<pose>_v1_0.png`.
  - Clothing: `item_<assetKey>_<fitGroup>_<pose>_v1_0.png`.
  - Asset-catalog alias: drop the version (`item_hardHat_low_idle`).
- **Manifests:** one CSV per family, using the skill's `asset_manifest.csv` columns plus `archetype`, `fitGroup`, `anchor` and `offsetX/offsetY` (pixels, for per-item nudges).
- **Versioning:** never overwrite an approved file; bump `_v1_1` and update the manifest. `assets.status` per breed: `none` → `vectorPlaceholder` → `inProduction` → `approved`.
- **Compatibility testing:** for each new item, render it on every archetype in its fit groups in idle and sit, on a light and a dark coat. A future debug screen can show the item × archetype grid using the vector renderer today and sprites later.

**Prompt templates.**
- Assemble each prompt as: Master Style + Camera + Dog Character Style + Identity Lock + pose + Output Lock + negatives (skill §"Model prompt assembly").
- A text prompt alone does not produce consistent, stackable layers. Expect to generate a reference, then trace or clean up into layers by hand.
- Always attach the rig sheet or an approved base as a reference.

*Base body (per archetype × pose):*
> Polished approachable cartoon mobile-game art, clean shaded shapes, no outlines like a sticker. Side view of a {archetype description} dog body facing right, head turned three-quarters toward the viewer, standing on a flat ground line at 93% of the canvas height, in the "{pose}" pose. Neutral mid-gray fur with soft top-left lighting so it can be recolored, no markings, no collar. Square 1024×1024 canvas, transparent background, no shadow, no text, no border. Match the proportions in the attached rig sheet exactly.

*Coat layer:*
> Same canvas, camera and pose as the attached base body. Draw only the {coat type: fluffy double coat / long flowing coat / tight curls / cords / wiry coat} silhouette that sits over the body, in neutral gray, transparent everywhere else. Do not redraw the body or legs.

*Marking mask:*
> Same canvas, camera and pose as the attached base body. Paint only the {marking: saddle / tan points / tuxedo chest and paws / brindle stripes} area in flat white on transparent, with soft edges. No shading, nothing else.

*Clothing item (per fit group × pose):*
> Same canvas, camera and pose as the attached {fit group} base body. Draw only a {item description, e.g. "yellow construction hard hat"} worn at the {slot} attachment point, in neutral colors that can be tinted, with the same lighting. Transparent everywhere else. The item must not cover the eyes unless it is eyewear. No dog, no background, no text.

*Named-dog identity (unchanged from the skill):* use the dog's real photos and approved sheet as references. Identity locks override the generic archetype.

---

## 8. Phased plan

| Phase | Scope | Status |
|---|---|---|
| **1. Foundation** | Audit; schemas; data models; 12 archetypes and 9 coat types; rig and attachment points; slots, layers and fit rules; renderer contract; asset standards | **Done** (this document, engine, tests) |
| **2. Functional prototype** | 8 prototype breeds plus starter and named breeds, multiple appearances, 37-item wardrobe; collect, name, customize, jobs, saving | **Done in code** (vector placeholder art; app uncompiled; needs Mac build and playtest) |
| **3. Database & collection** | Verify registry data in batches of ~20; split breed files; add breeds in priority order (most popular breeds first, then by archetype coverage); Breed Book completion achievements; per-dog achievements ("worked 100 hours"); Runway screen (pose the dog, background, share image) | Not started |
| **4. Content & art** | Layered raster art per §7, first for the 5 most-used archetypes; new collections (the 5 planned ones); seasonal calendar; Vault for premium cosmetics if approved (§12) | Not started |

---

## 9. Technical risks and dependencies

| Risk | Impact | Mitigation |
|---|---|---|
| App code was not compiled in this session | Swift errors could appear in Xcode | Engine is compiled and tested; `PublicAPITests` checks every engine API the app uses through the public interface; build on the Mac first |
| SwiftUI re-renders every 0.1 s | Battery and CPU with large kennels | `DogFigure` is Equatable; next step is splitting `GameStore` into smaller observable objects |
| Unverified registry facts | Wrong facts shown to players | UI labels every breed "Not yet verified" with sources; verification workflow §5.3 |
| Careers speed up pacing | First session ~9% faster for a perfect player | Bonuses halved once; tune `careerLadder` in characters.json; simulator `--jobs` |
| Two progression tracks per dog | Player confusion | Separate profile sections; revisit after playtest (§2.4) |
| Raster art consistency across layers | Layers don't line up; generated art drifts | Shared canvas and rig; manifests with offsets; human cleanup; approval gates from the skill |
| Content growth (400 breeds, 100s of items) | One huge JSON file; slow linear lookups | Split files; build dictionaries in the catalog (lookups are linear today, fine at current size) |
| Save migration | Lost or duplicated dogs | 2→3 migration test; `normalize` is idempotent (tested); never deletes a dog |
| No Xcode project change needed | — | The project uses synchronized folders, so `characters.json` and the new Swift files are included automatically (verify in Xcode's target membership) |

---

## 10. Existing assets that need changes

| Asset | Change |
|---|---|
| `diesel_*`, `yeti_*` sprites (7 poses, non-square ~350×425 canvases, no layers) | Re-export on the square standard canvas with the ground line at 93%, so they can share the rig. To wear outfits they need layered versions (body, head, tail separate) or a custom per-dog fit. Until then the Dressing Room shows them with the vector body. |
| `dogs_hero` image | Unchanged (marketing art). |
| `ManagerPortrait` entries in economy.json | Still used for the head and in manager cards. For named dogs, `templateLooks` in characters.json is now the source of the full look; keep both in sync until portraits are generated from looks (already the case for dogs without sprites). |
| Astro and Mildred | Looks are provisional, from the skill's baselines ("medium/larger", "long, low and short-legged"); confirm against reference photos. |
| Skill package `dog-game-character-creator` | Add a "customization layer" section: camera exception, grayscale and tint masks, fit groups, naming from §7. |

---

## 11. Monetization guardrails (spec §12)

- **Implemented:**
  - Items cost Golden Bones (earnable from achievements, also sold in the store).
  - Everything that gives gameplay power comes from play: adoption spaces, careers, skills.
  - Outfit preset slots have a future purchase hook (`extraOutfitPresets`), set to 0.
  - One "Planned" premium item (Sparkle Aura) shows how the Vault would look. It cannot be bought and says so.
- **Not implemented, by design:** real-money cosmetic purchases, bundles and rewarded ads for items. When added, they should only ever grant `store`-kind items, outfit slots or fantasy colors: nothing that changes income.

## 12. Decisions needed from you

1. **Paid dogs with boosts.** v0.2 made Pickles, Waffles and Teddy store exclusives with real boosts (your request), which conflicts with §12 of this spec. Options:
   - keep as is;
   - make paid dogs cosmetic-equivalent (same boost as a free dog, unique look);
   - keep paid dogs but cap their boost below the best free dogs.

   My recommendation is the second option.
2. **Template-only breeds.** Pug, French Bulldog and Goldendoodle can only come with their named dog (store). Should players be able to adopt plain ones for free?
3. **Career pacing.** Keep careers making the game ~9% faster for efficient players, or slow the base economy to compensate?
4. **Art direction.** Commission the layered raster set (§7), or keep the vector look as the game's actual style?

---

## 13. Decision log

| # | Decision | Why |
|---|---|---|
| D1 | Character content in a separate `characters.json` loaded into `CharacterCatalog` | Content scale and ownership differ from economy balance; can be split later |
| D2 | Named dogs from economy.json stay as "templates"; each recruited one gets a `DogCharacter` | Keeps v0.2 boosts and saves working; one place for looks, outfits and careers |
| D3 | Breeds carry no gameplay stats | Spec requirement; avoids "best breed" metas |
| D4 | 12 body archetypes + 9 coat types as independent layers | Fewer assets, more combinations; corded/long are coats, not bodies |
| D5 | One `BodyRig` function derives all anchors | Renderer, manifests and tests agree; art pipeline uses the same numbers |
| D6 | Vector `Canvas` renderer as placeholder; layered raster recommended for final art | No assets needed now; data model proven before spending on art |
| D7 | Clothing art per fit group (5), head/eye/held items scale-only | Cuts clothing art by about 60% versus per archetype |
| D8 | Adoption free, limited by kennel spaces unlocked by progress | No pay-to-progress; more dogs = more jobs = progression reward |
| D9 | One dog per business; careers persist through prestige; XP pauses while closed | Simple mental model; first dog stays meaningful; no wasted progress |
| D10 | Story dogs' natural look is locked; starter and adopted dogs can be restyled | Respects real-dog identity locks from the art skill |
| D11 | Items owned once, shared by the kennel | Players collect, not grind duplicates |
| D12 | Golden Bones for items; no new currency | Fewer currencies; GB already exist and are earnable |
| D13 | Free items and met unlocks are granted automatically; seasonal items claimed in season | Less friction; seasonal claim is a reason to return |
| D14 | Rarity only on items, visual only | Spec: rarity not tied to power |
| D15 | Harmful or disqualified traits omitted and documented per breed | Spec §5 ethics |
| D16 | Registry facts shipped as "unverified" with sources | Honesty over completeness |
| D17 | Career bonuses halved after simulation | Keep the slower pacing you asked for in v0.2 |
| D18 | Personality is cosmetic (profile flavor) | Avoid hidden stat systems; future use: bark lines |

## 14. How to add content (no code changes)

- **New breed:** add a `breeds[]` record using existing archetype, color, marking and eye ids. Run `swift test` from `Engine/IdleEngine`.
- **New color or marking:** add to `coatColors` or `markings`. A marking needs a render key the renderer knows (listed on `MarkingDef.render`); otherwise it draws nothing until code supports it.
- **New wardrobe item:** add to `items[]` with an existing `style`. A new style needs one new case in `DogFigure.swift` (placeholder) or new art (raster).
- **New collection:** add to `collections[]` and set `collection` on its items.
- **Rebalance careers:** edit `careerLadder` and `kennel`, then run `python3 Tools/simulate_economy.py --jobs`.
