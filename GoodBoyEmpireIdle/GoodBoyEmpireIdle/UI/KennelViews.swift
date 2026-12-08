import SwiftUI
import IdleEngine

/// Identifies a dog for `.sheet(item:)`.
struct DogSheetID: Identifiable, Hashable { let id: String }

/// A dog's full-body figure (placeholder vector art), dressed in what they wear.
struct KennelDogFigure: View {
    @EnvironmentObject var store: GameStore
    let dog: DogCharacter
    var size: CGFloat = 120
    var relativeSize = false

    var body: some View {
        if let look = store.look(dog) {
            DogFigure(look: look, worn: store.worn(dog), size: size, relativeSize: relativeSize)
        } else {
            Image(systemName: "pawprint.fill").font(.system(size: size * 0.4)).foregroundStyle(Theme.inkSoft)
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Kennel grid (top of the Kennel tab)

struct KennelSection: View {
    @EnvironmentObject var store: GameStore
    @State private var profile: DogSheetID?
    @State private var adopting = false
    @State private var breedBook = false

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let s = store.state
        let sim = store.sim
        let dogs = store.kennelDogs
        let open = sim.adoptionSlotsOpen(s)
        let used = s.kennel.adoptedCount
        VStack(spacing: 12) {
            SectionTitle(title: "Your Kennel · \(dogs.count)",
                         subtitle: "Every dog is one of a kind: name them, dress them and give them a job. A working dog boosts that business and climbs the career ladder, even across \(store.config.currency.prestigeAction.lowercased()).")
            if let title = s.kennel.activeTitle {
                Label(title, systemImage: "rosette").font(.game(.caption, weight: .heavy)).foregroundStyle(Theme.bone)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                Button { adopting = true } label: { Label("Adopt", systemImage: "plus.circle.fill") }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: used < open))
                    .disabled(used >= open)
                Button { breedBook = true } label: { Label("Breed Book", systemImage: "book.closed.fill") }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.yeti, enabled: true))
                Spacer(minLength: 0)
            }
            Text(adoptionLine(open: open, used: used))
                .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(dogs) { d in
                    Button { profile = DogSheetID(id: d.id) } label: { KennelDogTile(dog: d) }
                        .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $profile) { p in DogProfileView(dogID: p.id) }
        .sheet(isPresented: $adopting) { AdoptView() }
        .sheet(isPresented: $breedBook) { BreedBookView() }
    }

    private func adoptionLine(open: Int, used: Int) -> String {
        let spaces = "Adoption spaces: \(used)/\(open) used."
        guard let next = store.sim.nextAdoptionSlot(store.state) else { return spaces }
        return spaces + " Next space: " + ConditionText.describe(next, config: store.config).lowercased() + "."
    }
}

struct KennelDogTile: View {
    @EnvironmentObject var store: GameStore
    let dog: DogCharacter

    var body: some View {
        let canPromote = store.sim.canPromote(dog.id, store.state)
        VStack(spacing: 4) {
            KennelDogFigure(dog: dog, size: 112)
                .overlay(alignment: .topTrailing) {
                    if dog.favorite { Image(systemName: "star.fill").foregroundStyle(Theme.bone) }
                }
                .overlay(alignment: .topLeading) {
                    if canPromote { Pill(text: "Promote!", tint: Theme.leaf) }
                }
            Text(dog.name).font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(store.catalog.breed(dog.appearance.breedID)?.name ?? "")
                .font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft).lineLimit(1)
            Text(store.jobLine(dog))
                .font(.game(.caption2, weight: .semibold)).foregroundStyle(dog.job == nil ? Theme.inkSoft : Theme.leaf)
                .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .gameCard(tint: dog.templateID == store.starterID ? Theme.diesel : nil, padding: 8)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(dog.name)'s profile")
    }
}

// MARK: - Dog profile

struct DogProfileView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    let dogID: String

    @State private var name = ""
    @State private var pickingJob = false
    @State private var restyling = false
    @State private var changingStarter = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let dog = store.dog(dogID) {
                    content(dog)
                } else {
                    Text("This dog isn't in your kennel.").padding()
                }
            }
            .background(GameBackground())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { commitName(); dismiss() } } }
        }
        .sheet(isPresented: $pickingJob) { JobPickerSheet(dogID: dogID) }
        .sheet(isPresented: $restyling) { AdoptView(editingDogID: dogID) }
        .sheet(isPresented: $changingStarter) { StarterPickerView(isEditing: true) }
    }

    private func content(_ dog: DogCharacter) -> some View {
        let catalog = store.catalog
        let breed = catalog.breed(dog.appearance.breedID)
        let size = breed?.sizeVarieties.first { $0.id == dog.appearance.sizeID }
        let coat = breed?.coatVarieties.first { $0.id == dog.appearance.coatID }
        let manager = dog.templateID.flatMap { store.config.manager($0) }
        return ScrollView {
            VStack(spacing: 12) {
                // Hero
                VStack(spacing: 6) {
                    KennelDogFigure(dog: dog, size: 230)
                        .overlay(alignment: .topTrailing) {
                            Button { store.setFavorite(dog.id, !dog.favorite) } label: {
                                Image(systemName: dog.favorite ? "star.fill" : "star").font(.title2).foregroundStyle(Theme.bone)
                            }
                            .accessibilityLabel(dog.favorite ? "Remove from favorites" : "Add to favorites")
                        }
                    TextField("Name", text: $name)
                        .font(.game(.title2, weight: .heavy)).multilineTextAlignment(.center)
                        .textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done)
                        .focused($nameFocused)
                        .onSubmit { commitName() }
                        .onChange(of: nameFocused) { _, focused in if !focused { commitName() } }
                        .onChange(of: name) { _, new in
                            if new.count > IdleSimulation.maxDogNameLength { name = String(new.prefix(IdleSimulation.maxDogNameLength)) }
                        }
                    Text([breed?.name, (breed?.sizeVarieties.count ?? 0) > 1 ? size?.name : nil, (breed?.coatVarieties.count ?? 0) > 1 ? coat?.name : nil]
                            .compactMap { $0 }.joined(separator: " · "))
                        .font(.game(.subheadline, weight: .bold)).foregroundStyle(Theme.inkSoft)
                    if let m = manager, m.kind != .starter {
                        Text(m.title).font(.game(.caption, weight: .bold)).foregroundStyle(store.tint(for: m.id))
                    }
                    personalityMenu(dog)
                    HStack(spacing: 8) {
                        NavigationLink { DressingRoomView(dogID: dog.id) } label: { Label("Dressing Room", systemImage: "tshirt.fill") }
                            .buttonStyle(ChunkyButtonStyle(tint: Theme.diesel, enabled: true))
                        if store.sim.canRestyle(dog) {
                            Button { restyling = true } label: { Label("Restyle", systemImage: "paintbrush.fill") }
                                .buttonStyle(ChunkyButtonStyle(tint: Theme.yeti, enabled: true))
                        }
                    }
                    if dog.templateID == store.starterID {
                        Button("Change breed") { changingStarter = true }
                            .font(.game(.footnote, weight: .bold))
                    } else if !store.sim.canRestyle(dog) {
                        Text("\(dog.name)'s natural look is based on a real dog, so it stays the same. Outfits are fair game!")
                            .font(.game(.caption2)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .gameCard(tint: store.tint(for: dog.templateID ?? ""))

                careerCard(dog)

                if let m = manager {
                    SectionTitle(title: "Manager boost", subtitle: "Named dogs also boost every business in their specialty, whatever job they hold.")
                    DogCard(manager: m, showsHeader: false)
                }

                if let breed {
                    NavigationLink { BreedDetailView(breed: breed) } label: {
                        Label("About the \(breed.name)", systemImage: "book.closed.fill")
                            .font(.game(.subheadline, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .gameCard(padding: 12)
                }

                Text("Joined \(dog.acquiredAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
            }
            .padding(16)
        }
        .onAppear { name = dog.name }
    }

    private func personalityMenu(_ dog: DogCharacter) -> some View {
        let current = store.catalog.personality(dog.personalityID)
        return Menu {
            ForEach(store.catalog.personalities) { p in
                Button(p.name) { store.setPersonality(dog.id, p.id) }
            }
        } label: {
            HStack(spacing: 4) {
                Pill(text: current?.name ?? "Personality", tint: Theme.yeti)
                if let current { Text(current.blurb).font(.game(.caption)).foregroundStyle(Theme.inkSoft) }
            }
        }
        .accessibilityLabel("Personality: \(current?.name ?? "none"). Tap to change.")
    }

    private func careerCard(_ dog: DogCharacter) -> some View {
        let sim = store.sim
        let catalog = store.catalog
        let rung = catalog.rung(dog.careerRung)
        let next = sim.nextRung(dog)
        let prevXP = rung.xpRequired
        let progress = next.map { min(1, (dog.xp - prevXP) / max(1, $0.xpRequired - prevXP)) } ?? 1
        let skills = dog.skills.map { ($0.key, sim.skillLevel($0.value)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(4)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "briefcase.fill").foregroundStyle(Theme.leaf)
                Text("Career: \(rung.title)").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                Spacer()
                Text("Rung \(dog.careerRung + 1)/\(catalog.careerLadder.count)").font(.game(.caption, weight: .bold)).foregroundStyle(Theme.inkSoft)
            }
            if let next {
                GameProgressBar(value: progress, tint: Theme.leaf, height: 12)
                HStack {
                    Text(sim.canPromote(dog.id, store.state) ? "Ready for \(next.title)!"
                         : "Next: \(next.title) after \(NumberFormatting.duration(max(0, next.xpRequired - dog.xp))) more work")
                        .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    if sim.canPromote(dog.id, store.state) {
                        Button("Promote") { store.promote(dog.id) }
                            .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: true))
                    }
                }
            } else {
                Text("Top of the ladder. What a career!").font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    if let job = dog.job, let b = sim.businessConfig(job) {
                        Text("Works at \(b.name)").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                        Text(sim.level(job, store.state) > 0 ? "+\(percent(sim.jobBonus(dog, at: job))) profit there"
                                                             : "Waiting for the business to reopen")
                            .font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                    } else {
                        Text("Off duty").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                        Text("Working dogs earn XP and boost one business.").font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                    }
                }
                Spacer()
                Button(dog.job == nil ? "Find a job" : "Change job") { pickingJob = true }
                    .buttonStyle(ChunkyButtonStyle(tint: Theme.diesel, enabled: true))
                    .fixedSize()
            }
            if !skills.isEmpty {
                HStack(spacing: 6) {
                    Text("Skills:").font(.game(.caption2, weight: .bold)).foregroundStyle(Theme.inkSoft)
                    ForEach(Array(skills), id: \.0) { tag, level in Pill(text: "\(tag) \(level)", tint: Theme.leaf.opacity(0.85)) }
                }
            }
            if !dog.history.isEmpty {
                Divider()
                Text("Work history").font(.game(.caption, weight: .heavy)).foregroundStyle(Theme.inkSoft)
                ForEach(Array(dog.history.suffix(5).reversed().enumerated()), id: \.offset) { _, e in
                    let bName = store.sim.ref(forBusiness: e.businessID).flatMap { sim.businessConfig($0)?.name } ?? e.businessID
                    HStack {
                        Text(bName).font(.game(.caption, weight: .bold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(catalog.rung(e.startRung).title)\(e.endedAt == nil ? " · now" : " → \(catalog.rung(e.endRung ?? e.startRung).title)") · \(NumberFormatting.duration(e.xpEarned))")
                            .font(.game(.caption2)).foregroundStyle(Theme.inkSoft).monospacedDigit()
                    }
                }
            }
        }
        .gameCard(tint: Theme.leaf)
    }

    private func commitName() {
        guard let dog = store.dog(dogID) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { name = dog.name; return }
        if trimmed != dog.name { store.renameDog(dogID, to: trimmed) }
    }
}

func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

// MARK: - Choosing a job

/// Every open business, best bonus first, with who works there now.
struct JobPickerSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    let dogID: String

    var body: some View {
        let s = store.state
        let sim = store.sim
        NavigationStack {
            List {
                if let dog = store.dog(dogID) {
                    if dog.job != nil {
                        Button("Take the day off (off duty)") { store.assignJob(dogID, to: nil); dismiss() }
                    }
                    ForEach(store.config.territories.filter { s.territories[$0.id]?.unlocked == true }) { t in
                        Section(t.name) {
                            ForEach(t.businesses.filter { sim.level(BusinessRef(territoryID: t.id, businessID: $0.id), s) > 0 }) { b in
                                let ref = BusinessRef(territoryID: t.id, businessID: b.id)
                                let current = sim.employee(at: ref, s)
                                Button {
                                    store.assignJob(dogID, to: ref, replacing: true)
                                    dismiss()
                                } label: {
                                    HStack {
                                        SymbolTile(symbol: b.symbol, colorHex: b.colorHex, size: 36)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(b.name).font(.game(.subheadline, weight: .bold)).foregroundStyle(Theme.ink)
                                            Text(current.map { $0.id == dogID ? "Works here now" : "\($0.name) works here (they'll go off duty)" } ?? "Open position")
                                                .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                                        }
                                        Spacer()
                                        Text("+\(percent(sim.jobBonus(dog, at: ref)))").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.leaf)
                                    }
                                }
                                .disabled(current?.id == dogID)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Choose a job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

// MARK: - Who works at a business (inside the business sheet)

struct BusinessEmployeeSection: View {
    @EnvironmentObject var store: GameStore
    let ref: BusinessRef
    @State private var picking = false

    var body: some View {
        let sim = store.sim
        let s = store.state
        let employee = sim.employee(at: ref, s)
        HStack(spacing: 12) {
            if let d = employee {
                KennelDogFigure(dog: d, size: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(d.name) works here").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                    Text("\(store.catalog.rung(d.careerRung).title) · +\(percent(sim.jobBonus(d, at: ref))) profit")
                        .font(.game(.caption, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                }
            } else {
                Image(systemName: "person.crop.circle.badge.plus").font(.largeTitle).foregroundStyle(Theme.inkSoft)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open position").font(.game(.headline, weight: .heavy)).foregroundStyle(Theme.ink)
                    Text("Give a dog a job here for a career bonus.").font(.game(.caption)).foregroundStyle(Theme.inkSoft)
                }
            }
            Spacer(minLength: 0)
            Button(employee == nil ? "Hire" : "Change") { picking = true }
                .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: !s.kennel.dogs.isEmpty))
                .disabled(s.kennel.dogs.isEmpty)
                .fixedSize()
        }
        .gameCard(tint: Theme.leaf, padding: 12)
        .sheet(isPresented: $picking) { EmployeePickerSheet(ref: ref) }
    }
}

struct EmployeePickerSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    let ref: BusinessRef

    var body: some View {
        let sim = store.sim
        let s = store.state
        let dogs = store.kennelDogs.sorted { sim.jobBonus($0, at: ref) > sim.jobBonus($1, at: ref) }
        NavigationStack {
            List {
                if let current = sim.employee(at: ref, s) {
                    Button("Send \(current.name) off duty") { store.assignJob(current.id, to: nil); dismiss() }
                }
                ForEach(dogs) { d in
                    Button {
                        store.assignJob(d.id, to: ref, replacing: true)
                        dismiss()
                    } label: {
                        HStack {
                            KennelDogFigure(dog: d, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).font(.game(.subheadline, weight: .bold)).foregroundStyle(Theme.ink)
                                Text(store.jobLine(d)).font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                            }
                            Spacer()
                            Text("+\(percent(sim.jobBonus(d, at: ref)))").font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.leaf)
                        }
                    }
                    .disabled(d.job == ref)
                }
            }
            .navigationTitle("Who works here?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
