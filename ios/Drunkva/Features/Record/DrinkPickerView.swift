import SwiftUI

/// The full pour builder: pick a category, pick a preset or dial in your own
/// measure, then rate it and say what it cost.
@MainActor
struct DrinkPickerView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var venue: String

    @State private var category = "beer"
    @State private var name = ""
    @State private var volume: Double = 330
    @State private var abv: Double = 5
    @State private var price = ""
    @State private var rating = 0
    @State private var venueField = ""

    private var units: Double {
        (volume * (abv / 100) * 0.789 / 14 * 100).rounded() / 100
    }

    private var presets: [DrinkPreset] {
        (store.catalog?.presets ?? []).filter { $0.category == category }
    }

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.3, speed: 0.7)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Capsule().fill(Ink.hairline).frame(width: 40, height: 4)
                        .frame(maxWidth: .infinity)

                    NeonTitle(text: "WHAT IS IT", size: 28)

                    categoryStrip
                    presetStrip
                    measure
                    extras

                    NeonButton(title: "Log \(Fmt.units(units)) units", systemImage: "plus.circle.fill") {
                        Task {
                            await store.logDrink(
                                NewDrink(
                                    name: name.isEmpty ? defaultName : name,
                                    category: category,
                                    volumeMl: volume,
                                    abv: abv,
                                    venue: venueField.isEmpty ? nil : venueField,
                                    price: Double(price),
                                    rating: rating == 0 ? nil : rating
                                )
                            )
                            dismiss()
                        }
                    }

                    Color.clear.frame(height: 30)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .onAppear { venueField = venue }
    }

    private var defaultName: String {
        store.catalog?.categories.first(where: { $0.id == category })?.label ?? "Drink"
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(store.catalog?.categories ?? []) { option in
                    Button {
                        category = option.id
                        Haptics.tap()
                    } label: {
                        HStack(spacing: 6) {
                            Text(option.emoji).font(.system(size: 15))
                            Text(option.label).font(.label(13))
                        }
                        .foregroundStyle(category == option.id ? Ink.void : Ink.mist)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(
                            Capsule().fill(category == option.id
                                ? AnyShapeStyle(Ink.tint(option.tint))
                                : AnyShapeStyle(Color.white.opacity(0.06)))
                        )
                        .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
        .scrollIndicators(.hidden)
    }

    private var presetStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Usual suspects")
            FlowRow(spacing: 7) {
                ForEach(presets) { preset in
                    Button {
                        name = preset.name
                        volume = preset.volumeMl
                        abv = preset.abv
                        Haptics.tap()
                    } label: {
                        Chip(
                            text: "\(preset.name) · \(Fmt.units(preset.units))u",
                            tint: Ink.category(preset.category),
                            filled: name == preset.name
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .glassCard(padding: 18)
    }

    private var measure: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "The measure", trailing: "\(Fmt.units(units)) std drinks")

            TextField(defaultName, text: $name)
                .textFieldStyle(.plain)
                .font(.label(16))
                .foregroundStyle(Ink.chalk)
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))

            slider(
                label: "Volume",
                value: $volume,
                range: 25...750,
                step: 5,
                display: "\(Int(volume)) ml",
                tint: Ink.cyan
            )

            slider(
                label: "Strength",
                value: $abv,
                range: 0...60,
                step: 0.5,
                display: String(format: "%.1f%%", abv),
                tint: Ink.magenta
            )

            HStack(spacing: 14) {
                LiquidGlass(level: min(units / 3, 1), tint: Ink.category(category), width: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.units(units))
                        .font(.readout(30))
                        .foregroundStyle(Ink.category(category))
                        .glow(Ink.category(category), radius: 14)
                    Text("standard drinks").eyebrowStyle()
                }
                Spacer()
            }
        }
        .glassCard(padding: 18)
    }

    private func slider(
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        display: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).eyebrowStyle()
                Spacer()
                Text(display)
                    .font(.label(14))
                    .foregroundStyle(tint)
            }
            Slider(value: value, in: range, step: step)
                .tint(tint)
        }
    }

    private var extras: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Details", subtitle: "all optional")

            HStack(spacing: 9) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(Ink.acid)
                TextField("Venue", text: $venueField)
                    .textFieldStyle(.plain)
                    .font(.body(14))
                    .foregroundStyle(Ink.chalk)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(Capsule().fill(Color.white.opacity(0.06)))

            HStack(spacing: 9) {
                Image(systemName: "creditcard").foregroundStyle(Ink.blush)
                TextField("Price", text: $price)
                    .textFieldStyle(.plain)
                    .font(.body(14))
                    .foregroundStyle(Ink.chalk)
                    #if canImport(UIKit)
                    .keyboardType(.decimalPad)
                    #endif
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(Capsule().fill(Color.white.opacity(0.06)))

            VStack(alignment: .leading, spacing: 8) {
                Text("Rating").eyebrowStyle()
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            rating = rating == star ? 0 : star
                            Haptics.tap()
                        } label: {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 20))
                                .foregroundStyle(star <= rating ? Ink.amber : Ink.ghost)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }
}
