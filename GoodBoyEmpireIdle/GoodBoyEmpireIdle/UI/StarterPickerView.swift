import SwiftUI
import IdleEngine

/// First launch: pick a breed and name your first dog (the empire's Top Dog).
/// Also used from the Dogs tab to rename or change breed (purely cosmetic).
struct StarterPickerView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    var isEditing = false

    @State private var breedID: String = ""
    @State private var name: String = ""
    @FocusState private var nameFocused: Bool

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let breeds = store.config.starterBreeds
        let selected = store.config.breed(breedID) ?? breeds[0]

        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Text(isEditing ? "Your Top Dog" : "Every empire needs a Top Dog")
                        .font(.game(.title2, weight: .heavy)).foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                    Text(isEditing ? "Change your dog's name or look. Their bonuses stay the same."
                                   : "Pick your first dog and give them a name. They'll boost every business you own. More dogs join as you grow.")
                        .font(.game(.subheadline)).foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)

                // Big preview
                VStack(spacing: 4) {
                    if let look = store.catalog.starterLooks[selected.id].flatMap({ store.catalog.resolve($0) }) {
                        DogFigure(look: look, size: 170)
                    } else {
                        DrawnDogHead(portrait: selected.portrait, size: 120)
                    }
                    Text(displayName(for: selected))
                        .font(.game(.title3, weight: .heavy)).foregroundStyle(Theme.ink)
                    Text(selected.name).font(.game(.caption, weight: .bold)).foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity)
                .gameCard(tint: Theme.diesel)

                // Name
                VStack(alignment: .leading, spacing: 6) {
                    Text("Name").font(.game(.caption, weight: .heavy)).foregroundStyle(Theme.inkSoft)
                    TextField(selected.suggestedName, text: $name)
                        .font(.game(.title3, weight: .bold))
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($nameFocused)
                        .padding(.horizontal, 14).frame(minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.ink.opacity(0.15)))
                        .onChange(of: name) { _, new in
                            if new.count > IdleSimulation.maxDogNameLength {
                                name = String(new.prefix(IdleSimulation.maxDogNameLength))
                            }
                        }
                }

                // Breeds
                VStack(alignment: .leading, spacing: 8) {
                    Text("Breed").font(.game(.caption, weight: .heavy)).foregroundStyle(Theme.inkSoft)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(breeds) { breed in
                            breedTile(breed, selected: breed.id == selected.id)
                        }
                    }
                    Text("Every breed plays the same. Pick the one you love.")
                        .font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                }

                Button {
                    store.chooseStarter(breedID: selected.id, name: name)
                    if isEditing { dismiss() }
                } label: {
                    Text(isEditing ? "Save" : "Start the empire!")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle(tint: Theme.leaf, enabled: true))
                .padding(.top, 4)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(GameBackground())
        .onAppear {
            if let current = store.state.starterDog {
                breedID = current.breedID
                name = current.name
            } else {
                breedID = breeds[0].id
                name = breeds[0].suggestedName
            }
        }
    }

    private func displayName(for breed: BreedConfig) -> String {
        IdleSimulation.cleanDogName(name, fallback: breed.suggestedName)
    }

    private func breedTile(_ breed: BreedConfig, selected: Bool) -> some View {
        Button {
            // Swap in the new breed's suggested name unless the player typed their own.
            let typed = name.trimmingCharacters(in: .whitespaces)
            let wasSuggestion = typed.isEmpty || typed == store.config.breed(breedID)?.suggestedName
            breedID = breed.id
            if wasSuggestion { name = breed.suggestedName }
            HapticsService.purchase()
        } label: {
            VStack(spacing: 4) {
                DrawnDogHead(portrait: breed.portrait, size: 64)
                Text(breed.name).font(.game(.subheadline, weight: .heavy)).foregroundStyle(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(breed.blurb).font(.game(.caption2)).foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                    .frame(minHeight: 28, alignment: .top)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(selected ? Theme.diesel : Theme.ink.opacity(0.12), lineWidth: selected ? 3 : 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(breed.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
