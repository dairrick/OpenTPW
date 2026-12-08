import SwiftUI
import IdleEngine

/// Breed Book (every breed in characters.json, with registry facts and
/// verification status) and Lookbook (wardrobe collections, titles).
struct BreedBookView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Page", selection: $page) {
                    Text("Breeds").tag(0)
                    Text("Lookbook").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.vertical, 8)
                if page == 0 { breeds } else { LookbookView() }
            }
            .background(GameBackground())
            .navigationTitle(page == 0 ? "Breed Book" : "Lookbook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private var breeds: some View {
        let s = store.state
        let catalog = store.catalog
        let order = ["toy", "small", "medium", "large", "giant"]
        let groups = Dictionary(grouping: catalog.breeds, by: \.sizeClass)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Discovered \(s.kennel.discoveredBreeds.count) of \(catalog.breeds.count) breeds")
                    .font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                Text("Registry details are a prototype draft and are marked \"Not yet verified\" until they are checked against the AKC and UKC.")
                    .font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                ForEach(order.filter { groups[$0] != nil }, id: \.self) { size in
                    Text(size.capitalized).font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                    ForEach(groups[size]!.sorted { $0.name < $1.name }) { b in
                        NavigationLink { BreedDetailView(breed: b) } label: { BreedRow(breed: b) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
    }
}

private struct BreedRow: View {
    @EnvironmentObject var store: GameStore
    let breed: BreedRecord

    var body: some View {
        let discovered = store.state.kennel.discoveredBreeds.contains(breed.id)
        HStack(spacing: 12) {
            if let look = store.catalog.resolve(store.sim.defaultAppearance(for: breed)) {
                DogFigure(look: look, size: 64).saturation(discovered ? 1 : 0.15)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(breed.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                Text(registryLine(breed)).font(.game(.caption2, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                HStack(spacing: 4) {
                    if discovered { Pill(text: "In your kennel", tint: Theme.leaf) }
                    Pill(text: breed.availability == "shelter" ? "Adoptable" : "Named dog", tint: breed.availability == "shelter" ? Theme.yeti : Theme.bone)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(Theme.inkSoft)
        }
        .gameCard(padding: 10)
    }
}

func registryLine(_ b: BreedRecord) -> String {
    func part(_ name: String, _ r: RegistryListing) -> String? {
        switch r.status {
        case "recognized": return "\(name): \(r.group ?? "recognized")"
        case "fss": return "\(name): Foundation Stock"
        case "miscellaneous": return "\(name): Miscellaneous"
        default: return nil
        }
    }
    let parts = [part("AKC", b.akc), part("UKC", b.ukc)].compactMap { $0 }
    return parts.isEmpty ? "Not a registry breed" : parts.joined(separator: " · ")
}

/// Everything known about a breed, with a variety preview.
struct BreedDetailView: View {
    @EnvironmentObject var store: GameStore
    let breed: BreedRecord
    @State private var sizeID = ""
    @State private var coatID = ""
    @State private var colorID = ""

    var body: some View {
        var look = store.sim.defaultAppearance(for: breed)
        if !sizeID.isEmpty { look.sizeID = sizeID }
        if !coatID.isEmpty { look.coatID = coatID }
        if !colorID.isEmpty { look.colorID = colorID }
        let catalog = store.catalog
        let resolved = catalog.resolve(look)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 6) {
                    if let resolved { DogFigure(look: resolved, size: 220, relativeSize: true) }
                    if breed.sizeVarieties.count > 1 {
                        Picker("Size", selection: binding($sizeID, default: breed.sizeVarieties[0].id)) {
                            ForEach(breed.sizeVarieties) { Text($0.name).tag($0.id) }
                        }.pickerStyle(.segmented)
                    }
                    if breed.coatVarieties.count > 1 {
                        Picker("Coat", selection: binding($coatID, default: breed.coatVarieties[0].id)) {
                            ForEach(breed.coatVarieties) { Text($0.name).tag($0.id) }
                        }.pickerStyle(.segmented)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(breed.colors, id: \.self) { id in
                                if let c = catalog.color(id) {
                                    Button { colorID = id } label: {
                                        Circle().fill(Color(hex: c.hex)).frame(width: 26, height: 26)
                                            .overlay(Circle().strokeBorder(look.colorID == id ? Theme.ink : Theme.ink.opacity(0.15), lineWidth: look.colorID == id ? 3 : 1))
                                    }
                                    .buttonStyle(.plain).accessibilityLabel(c.name)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .gameCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text(breed.name).font(.game(.title2, weight: .heavy)).foregroundStyle(Theme.ink)
                    if !breed.alternateNames.isEmpty { fact("Also called", breed.alternateNames.joined(separator: ", ")) }
                    fact("AKC", listing(breed.akc))
                    fact("UKC", listing(breed.ukc))
                    if let other = breed.otherRegistries, !other.isEmpty { fact("Other", other.joined(separator: "\n")) }
                    fact("Origin", breed.origin)
                    fact("Bred for", breed.historicalPurpose)
                    fact("Size", breed.sizeClass.capitalized)
                    fact("Temperament", breed.temperament.joined(separator: ", "))
                    Text(breed.characteristics).font(.game(.footnote)).foregroundStyle(Theme.ink)
                    fact("Colors", breed.colors.compactMap { catalog.color($0)?.name }.joined(separator: ", "))
                    fact("Markings", breed.markings.compactMap { catalog.marking($0)?.name }.joined(separator: ", "))
                    if breed.sizeVarieties.count > 1 { fact("Sizes", breed.sizeVarieties.map(\.name).joined(separator: ", ")) }
                    if breed.coatVarieties.count > 1 { fact("Coats", breed.coatVarieties.map(\.name).joined(separator: ", ")) }
                    if let note = breed.availabilityNote { fact("How to get one", note) }
                }
                .gameCard()

                VStack(alignment: .leading, spacing: 6) {
                    Label(breed.verification.status == "verified" ? "Verified" : "Not yet verified",
                          systemImage: breed.verification.status == "verified" ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.game(.subheadline, weight: .heavy))
                        .foregroundStyle(breed.verification.status == "verified" ? Theme.leaf : Theme.bone)
                    if let notes = breed.verification.notes { Text(notes).font(.game(.caption)).foregroundStyle(Theme.inkSoft) }
                    ForEach(breed.verification.sources, id: \.self) { src in
                        if let url = URL(string: src) { Link(src, destination: url).font(.game(.caption2)) }
                    }
                    Text("Art: \(breed.assets.status == "vectorPlaceholder" ? "placeholder drawing (final art not made yet)" : breed.assets.status)")
                        .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                }
                .gameCard()
            }
            .padding(16)
        }
        .background(GameBackground())
        .navigationTitle(breed.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(_ value: Binding<String>, default d: String) -> Binding<String> {
        Binding(get: { value.wrappedValue.isEmpty ? d : value.wrappedValue }, set: { value.wrappedValue = $0 })
    }

    private func listing(_ r: RegistryListing) -> String {
        let status: String
        switch r.status {
        case "recognized": status = "Recognized" + (r.group.map { " · \($0) group" } ?? "")
        case "fss": status = "Foundation Stock Service"
        case "miscellaneous": status = "Miscellaneous class"
        default: status = "Not recognized"
        }
        return status + (r.notes.map { "\n\($0)" } ?? "")
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.game(.caption, weight: .heavy)).foregroundStyle(Theme.inkSoft).frame(width: 96, alignment: .leading)
            Text(value).font(.game(.caption)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Wardrobe collections, their progress and reward titles.
struct LookbookView: View {
    @EnvironmentObject var store: GameStore

    var body: some View {
        let s = store.state
        let catalog = store.catalog
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                titleCard
                ForEach(catalog.collections) { c in
                    let progress = store.sim.collectionProgress(c.id, s)
                    let done = s.kennel.completedCollections.contains(c.id)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(c.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                            Spacer()
                            if !c.released { Pill(text: "Planned", tint: Theme.inkSoft) }
                            else if done { Pill(text: "Complete", tint: Theme.leaf) }
                            else { Text("\(progress.owned)/\(progress.total)").font(.game(.caption, weight: .bold)).monospacedDigit() }
                        }
                        Text(c.description).font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                        if c.released && progress.total > 0 {
                            GameProgressBar(value: Double(progress.owned) / Double(progress.total), tint: Theme.leaf, height: 8)
                            Text(catalog.items(inCollection: c.id).map { (s.kennel.ownedItems.contains($0.id) ? "✓ " : "· ") + $0.name }.joined(separator: "   "))
                                .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                        }
                        if let t = c.rewardTitle { Text("Reward title: \(t)").font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.bone) }
                        if let r = c.rewardItemID.flatMap({ catalog.item($0) }) { Text("Reward item: \(r.name)").font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.bone) }
                    }
                    .gameCard(tint: done ? Theme.leaf : nil, padding: 12)
                    .opacity(c.released ? 1 : 0.6)
                }
            }
            .padding(16)
        }
    }

    private var titleCard: some View {
        let s = store.state
        return VStack(alignment: .leading, spacing: 6) {
            Text("Your title").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
            if s.kennel.titles.isEmpty {
                Text("Complete a collection to earn a title.").font(.game(.caption)).foregroundStyle(Theme.inkSoft)
            } else {
                Picker("Title", selection: Binding(get: { s.kennel.activeTitle ?? "" }, set: { store.setActiveTitle($0.isEmpty ? nil : $0) })) {
                    Text("None").tag("")
                    ForEach(s.kennel.titles.sorted(), id: \.self) { Text($0).tag($0) }
                }
            }
        }
        .gameCard(tint: Theme.bone, padding: 12)
    }
}
