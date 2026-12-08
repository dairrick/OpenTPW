import SwiftUI
import IdleEngine

/// Dress one dog: pick a slot, try items on, buy or claim them, recolor,
/// and save looks as outfits. Items are shared by the whole kennel; each dog
/// wears its own combination.
struct DressingRoomView: View {
    @EnvironmentObject var store: GameStore
    let dogID: String

    @State private var slotID = "head"
    /// An item shown on the dog without equipping it (locked or not yet bought).
    @State private var tryOn: EquippedItem?
    @State private var naming = false
    @State private var outfitName = ""

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        Group {
            if let dog = store.dog(dogID), let look = store.look(dog) {
                content(dog, look)
            } else {
                Text("This dog isn't in your kennel.")
            }
        }
        .navigationTitle("Dressing Room")
        .navigationBarTitleDisplayMode(.inline)
        .background(GameBackground())
        .alert("Name this outfit", isPresented: $naming) {
            TextField("Outfit name", text: $outfitName)
            Button("Save") { store.saveOutfit(dogID, name: outfitName); outfitName = "" }
            Button("Cancel", role: .cancel) { outfitName = "" }
        }
    }

    private func displayed(_ dog: DogCharacter) -> [String: EquippedItem] {
        var e = dog.equipped
        if let t = tryOn, let item = store.catalog.item(t.itemID) { e[item.slot] = t }
        return e
    }

    private func content(_ dog: DogCharacter, _ look: ResolvedLook) -> some View {
        let catalog = store.catalog
        // Store-only (planned) items are listed too, clearly marked, so players see what's coming.
        let slotItems = catalog.items.filter { $0.slot == slotID }
        return ScrollView {
            VStack(spacing: 12) {
                // Preview
                VStack(spacing: 6) {
                    DogFigure(look: look, worn: catalog.worn(displayed(dog)), size: 240)
                    if let t = tryOn, let item = catalog.item(t.itemID) {
                        tryOnBar(item, dog: dog)
                    } else {
                        Text(dog.name).font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                    }
                }
                .frame(maxWidth: .infinity)
                .gameCard(tint: Theme.diesel)

                // Slots
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(catalog.slots) { slot in
                            let worn = dog.equipped[slot.id] != nil
                            Button { slotID = slot.id; tryOn = nil } label: {
                                Label(slot.name, systemImage: slot.symbol)
                                    .font(.game(.caption, weight: .heavy))
                                    .padding(.horizontal, 10).padding(.vertical, 7)
                                    .foregroundStyle(slotID == slot.id ? .white : Theme.ink)
                                    .background(Capsule().fill(slotID == slot.id ? Theme.diesel : Theme.card))
                                    .overlay(alignment: .topTrailing) {
                                        if worn { Circle().fill(Theme.leaf).frame(width: 8, height: 8) }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(slotID == slot.id ? .isSelected : [])
                        }
                    }
                }

                // Worn item in this slot: colors + remove
                if let e = dog.equipped[slotID], let item = catalog.item(e.itemID) {
                    HStack(spacing: 8) {
                        Text("Wearing \(item.name)").font(.game(.footnote, weight: .bold)).foregroundStyle(Theme.ink)
                        Spacer()
                        if item.colors.count > 1 {
                            ForEach(Array(item.colors.enumerated()), id: \.offset) { i, hex in
                                Button { store.equip(item.id, colorIndex: i, on: dogID) } label: {
                                    Circle().fill(Color(hex: hex)).frame(width: 26, height: 26)
                                        .overlay(Circle().strokeBorder(i == e.colorIndex ? Theme.ink : Theme.ink.opacity(0.15), lineWidth: i == e.colorIndex ? 3 : 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Color \(i + 1)")
                            }
                        }
                        Button("Remove") { store.unequip(slot: slotID, on: dogID) }
                            .font(.game(.footnote, weight: .bold))
                    }
                    .gameCard(padding: 10)
                }

                // Items
                if slotItems.isEmpty {
                    Text("Nothing for this slot yet.").font(.game(.footnote)).foregroundStyle(Theme.inkSoft)
                }
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(slotItems) { item in
                        ItemCell(item: item, dog: dog, look: look, isTryOn: tryOn?.itemID == item.id) { tap(item, dog: dog) }
                    }
                }

                outfitsSection(dog)
            }
            .padding(16)
        }
    }

    private func tap(_ item: WardrobeItem, dog: DogCharacter) {
        let s = store.state
        let owned = s.kennel.ownedItems.contains(item.id)
        if owned, store.sim.canEquip(item.id, on: dog.id, s) == .ok {
            tryOn = nil
            if dog.equipped[item.slot]?.itemID == item.id {
                store.unequip(slot: item.slot, on: dog.id)
            } else {
                store.equip(item.id, colorIndex: 0, on: dog.id)
            }
        } else {
            tryOn = tryOn?.itemID == item.id ? nil : EquippedItem(itemID: item.id)
        }
    }

    private func tryOnBar(_ item: WardrobeItem, dog: DogCharacter) -> some View {
        let s = store.state
        let availability = store.sim.itemAvailability(item, s, now: store.now)
        let fit = store.sim.canEquip(item.id, on: dog.id, s)
        return VStack(spacing: 6) {
            Text("Trying on: \(item.name)").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
            Text(item.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
            if case .unavailable(let why) = fit { Text(why).font(.game(.caption, weight: .bold)).foregroundStyle(.red) }
            HStack {
                switch availability {
                case .buy(let price):
                    Button { store.getItem(item.id); tryOn = nil } label: {
                        HStack(spacing: 4) { Text("Buy"); GoldenBoneIcon(size: 16); Text(BigNumber.format(price)).monospacedDigit() }
                    }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.bone, enabled: s.goldenBones >= price))
                    .disabled(s.goldenBones < price)
                case .claimable:
                    Button("Claim free") { store.getItem(item.id); tryOn = nil }
                        .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: true))
                case .locked(let c):
                    Label(c.map { ConditionText.describe($0, config: store.config) } ?? "Collection reward", systemImage: "lock.fill")
                        .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                case .storeOnly:
                    Label("Planned premium cosmetic: not for sale in this build", systemImage: "bag")
                        .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                case .outOfSeason:
                    Label("Comes back next season", systemImage: "calendar")
                        .font(.game(.footnote, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                case .owned:
                    EmptyView()
                }
                Button("Take off") { tryOn = nil }.font(.game(.footnote, weight: .bold))
            }
        }
    }

    private func outfitsSection(_ dog: DogCharacter) -> some View {
        let limit = store.sim.outfitPresetLimit(store.state)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Saved outfits · \(dog.outfits.count)/\(limit)").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                Spacer()
                Button { naming = true } label: { Label("Save look", systemImage: "square.and.arrow.down.fill") }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.diesel, enabled: !dog.equipped.isEmpty && dog.outfits.count < limit))
                    .disabled(dog.equipped.isEmpty || dog.outfits.count >= limit)
            }
            if dog.outfits.isEmpty {
                Text("Save a look to switch back to it in one tap.").font(.game(.caption)).foregroundStyle(Theme.inkSoft)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(dog.outfits) { outfit in
                        VStack(spacing: 4) {
                            if let look = store.look(dog) {
                                DogFigure(look: look, worn: store.catalog.worn(outfit.items), size: 90)
                            }
                            Text(outfit.name).font(.game(.caption, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                            HStack(spacing: 6) {
                                Button("Wear") { store.applyOutfit(dog.id, outfitID: outfit.id) }
                                    .font(.game(.caption, weight: .heavy))
                                Button(role: .destructive) { store.deleteOutfit(dog.id, outfitID: outfit.id) } label: {
                                    Image(systemName: "trash")
                                }
                                .font(.caption)
                                .accessibilityLabel("Delete \(outfit.name)")
                            }
                        }
                        .frame(width: 110)
                        .gameCard(padding: 8)
                    }
                }
            }
        }
        .gameCard()
    }
}

/// One wardrobe item: the dog wearing it, rarity, and how to get it.
private struct ItemCell: View {
    @EnvironmentObject var store: GameStore
    let item: WardrobeItem
    let dog: DogCharacter
    let look: ResolvedLook
    let isTryOn: Bool
    let action: () -> Void

    var body: some View {
        let s = store.state
        let catalog = store.catalog
        let availability = store.sim.itemAvailability(item, s, now: store.now)
        let equipped = dog.equipped[item.slot]?.itemID == item.id
        let fits = item.fits(look.archetype.id)
        let rarity = catalog.rarity(item.rarity)
        let tint = Color(hex: rarity?.colorHex ?? "#8C8C8C")
        var preview = dog.equipped
        preview[item.slot] = EquippedItem(itemID: item.id, colorIndex: equipped ? dog.equipped[item.slot]!.colorIndex : 0)
        return Button(action: action) {
            VStack(spacing: 3) {
                DogFigure(look: look, worn: catalog.worn(preview), size: 78)
                    .saturation(availability == .owned ? 1 : 0.35)
                    .opacity(fits ? 1 : 0.4)
                Text(item.name).font(.game(.caption2, weight: .heavy)).foregroundStyle(Theme.ink)
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                status(availability, equipped: equipped, fits: fits)
            }
            .frame(maxWidth: .infinity, minHeight: 130)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isTryOn || equipped ? Theme.diesel : tint.opacity(0.6), lineWidth: isTryOn || equipped ? 3 : 1.5))
            .overlay(alignment: .topLeading) {
                Text((rarity?.name ?? item.rarity).uppercased()).font(.system(size: 8, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white).padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(tint)).padding(5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name), \(rarity?.name ?? item.rarity)")
    }

    @ViewBuilder private func status(_ a: ItemAvailability, equipped: Bool, fits: Bool) -> some View {
        let font = Font.game(.caption2, weight: .bold)
        if !fits {
            Text("Doesn't fit").font(font).foregroundStyle(.red)
        } else {
            switch a {
            case .owned: Text(equipped ? "Wearing" : "Owned").font(font).foregroundStyle(equipped ? Theme.diesel : Theme.leaf)
            case .buy(let p): HStack(spacing: 2) { GoldenBoneIcon(size: 11); Text(BigNumber.format(p)).font(font).monospacedDigit() }
            case .claimable: Text("Free").font(font).foregroundStyle(Theme.leaf)
            case .locked: Label("Locked", systemImage: "lock.fill").font(font).foregroundStyle(Theme.inkSoft)
            case .storeOnly: Text("Planned").font(font).foregroundStyle(Theme.inkSoft)
            case .outOfSeason: Text("Seasonal").font(font).foregroundStyle(Theme.inkSoft)
            }
        }
    }
}
