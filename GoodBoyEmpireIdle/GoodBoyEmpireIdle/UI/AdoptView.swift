import SwiftUI
import IdleEngine

/// Adopt a new dog (breed, size, coat, color, markings, eyes, personality,
/// name) or restyle an existing one's natural look (`editingDogID`).
/// Only options the breed allows are offered; fantasy colors appear once unlocked.
struct AdoptView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    var editingDogID: String? = nil

    @State private var look: DogAppearance?
    @State private var name = ""
    @State private var personalityID = ""

    var body: some View {
        NavigationStack {
            Group {
                if let look, let breed = store.catalog.breed(look.breedID) {
                    form(look, breed)
                } else {
                    ProgressView()
                }
            }
            .background(GameBackground())
            .navigationTitle(editingDogID == nil ? "Adopt a dog" : "Restyle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .onAppear(perform: start)
    }

    private var shelterBreeds: [BreedRecord] { store.catalog.breeds.filter { $0.availability == "shelter" } }

    private func start() {
        guard look == nil else { return }
        if let id = editingDogID, let d = store.dog(id) {
            look = d.appearance
        } else if let first = shelterBreeds.first {
            look = store.sim.defaultAppearance(for: first)
            personalityID = store.catalog.personalities.randomElement()?.id ?? ""
        }
    }

    private func form(_ current: DogAppearance, _ breed: BreedRecord) -> some View {
        let catalog = store.catalog
        let resolved = catalog.resolve(current)
        let problem = store.sim.appearanceProblem(current, store.state)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Preview
                VStack(spacing: 4) {
                    if let resolved { DogFigure(look: resolved, size: 220, relativeSize: true) }
                    Text(name.isEmpty ? breed.name : name).font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                    Text(breed.characteristics).font(.game(.caption)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .gameCard(tint: Theme.leaf)

                if editingDogID == nil {
                    group("Breed") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(shelterBreeds) { b in
                                    chip(b.name, selected: b.id == breed.id) { look = store.sim.defaultAppearance(for: b) }
                                }
                            }
                        }
                        Text("Breed is just for looks: every dog can do every job.")
                            .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                    }
                }
                if breed.sizeVarieties.count > 1 {
                    group("Size") {
                        flow(breed.sizeVarieties.map { ($0.id, $0.name) }, selected: current.sizeID) { look?.sizeID = $0 }
                        if let note = breed.sizeVarieties.first(where: { $0.id == current.sizeID })?.notes {
                            Text(note).font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                if breed.coatVarieties.count > 1 {
                    group("Coat") { flow(breed.coatVarieties.map { ($0.id, $0.name) }, selected: current.coatID) { look?.coatID = $0 } }
                }
                group("Color") {
                    swatches(breed.colors, selected: current.colorID) { look?.colorID = $0 }
                    let fantasy = catalog.coatColors.filter(\.fantasy)
                    if !fantasy.isEmpty {
                        Text("Fantasy colors").font(.game(.caption2, weight: .heavy)).foregroundStyle(Theme.inkSoft)
                        HStack(spacing: 8) {
                            ForEach(fantasy) { c in
                                let unlocked = store.sim.fantasyColorAllowed(c.id, store.state)
                                swatch(c, selected: current.colorID == c.id, locked: !unlocked) { if unlocked { look?.colorID = c.id } }
                            }
                        }
                        if let locked = fantasy.first(where: { !store.sim.fantasyColorAllowed($0.id, store.state) }), let c = locked.unlock {
                            Text("\(locked.name): \(ConditionText.describe(c, config: store.config).lowercased())")
                                .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                group("Markings") {
                    flow(breed.markings.compactMap { id in catalog.marking(id).map { (id, $0.name) } }, selected: current.markingID) { id in
                        look?.markingID = id
                        if catalog.marking(id)?.usesSecondColor == true, look?.markingColorID == nil {
                            look?.markingColorID = (breed.markingColors ?? breed.colors).first
                        }
                    }
                    if catalog.marking(current.markingID)?.usesSecondColor == true {
                        Text("Marking color").font(.game(.caption2, weight: .heavy)).foregroundStyle(Theme.inkSoft)
                        swatches(breed.markingColors ?? breed.colors, selected: current.markingColorID ?? "") { look?.markingColorID = $0 }
                    }
                }
                group("Eyes") {
                    HStack(spacing: 8) {
                        ForEach(breed.eyeColors, id: \.self) { id in
                            if let e = catalog.eyeColor(id) {
                                Button { look?.eyeColorID = id } label: {
                                    Circle().fill(Color(hex: e.hex)).frame(width: 30, height: 30)
                                        .overlay(Circle().strokeBorder(current.eyeColorID == id ? Theme.ink : .clear, lineWidth: 3))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(e.name)
                            }
                        }
                    }
                }
                if let ears = breed.earOptions, ears.count > 1 {
                    group("Ears") {
                        flow(ears.map { ($0, $0 == "semiErect" ? "Semi-erect" : $0.capitalized) }, selected: current.ears ?? breed.ears) { look?.ears = $0 }
                    }
                }
                if editingDogID == nil {
                    group("Personality") {
                        flow(catalog.personalities.map { ($0.id, $0.name) }, selected: personalityID) { personalityID = $0 }
                        if let p = catalog.personality(personalityID) {
                            Text(p.blurb).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    group("Name") {
                        TextField(breed.name, text: $name)
                            .font(.game(.title3, weight: .bold))
                            .textInputAutocapitalization(.words).autocorrectionDisabled()
                            .padding(.horizontal, 12).frame(minHeight: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                            .onChange(of: name) { _, new in
                                if new.count > IdleSimulation.maxDogNameLength { name = String(new.prefix(IdleSimulation.maxDogNameLength)) }
                            }
                    }
                }
                if let problem {
                    Text(problem).font(.game(.footnote, weight: .bold)).foregroundStyle(.red)
                }
                Button(editingDogID == nil ? "Adopt \(name.isEmpty ? "this dog" : name)!" : "Save look") { confirm(current) }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: problem == nil))
                    .disabled(problem != nil)
                    .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
    }

    private func confirm(_ current: DogAppearance) {
        if let id = editingDogID {
            store.setAppearance(id, current)
            dismiss()
        } else if store.adopt(current, name: name, personalityID: personalityID) {
            dismiss()
        }
    }

    // MARK: Small builders

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
            content()
        }
        .gameCard(padding: 12)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.game(.caption, weight: .heavy))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .foregroundStyle(selected ? .white : Theme.ink)
                .background(Capsule().fill(selected ? Theme.leaf : Theme.background))
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func flow(_ options: [(String, String)], selected: String, pick: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { id, title in chip(title, selected: id == selected) { pick(id) } }
            }
        }
    }

    private func swatches(_ ids: [String], selected: String, pick: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ids, id: \.self) { id in
                    if let c = store.catalog.color(id) { swatch(c, selected: id == selected, locked: false) { pick(id) } }
                }
            }
        }
    }

    private func swatch(_ c: CoatColorDef, selected: Bool, locked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Circle().fill(Color(hex: c.hex)).frame(width: 32, height: 32)
                    .overlay(Circle().strokeBorder(selected ? Theme.ink : Theme.ink.opacity(0.15), lineWidth: selected ? 3 : 1))
                    .overlay { if locked { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.white) } }
                Text(c.name).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(Theme.inkSoft).lineLimit(1)
            }
            .frame(width: 52)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.name + (locked ? ", locked" : ""))
    }
}
