import SwiftUI

/// Typing statistics › Labs › Typing statistics: the switch, and while it's on today's words,
/// speed and streak, the last seven days, and Reset. Rows of the card `LabsSection` draws.
struct TypingStatsSettingsSection: View {
    @Binding var revision: Int
    @State private var summary = TypingStatsSettings().summary
    @State private var confirmingReset = false
    @Environment(\.scenePhase) private var scenePhase

    private var isEnabled: Bool {
        _ = revision
        return TypingStatsSettings().isEnabled
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsToggleRow(
                title: String(localized: "Typing statistics"),
                detail: String(localized: "Counts the words you type with Hex each day, your speed and your streak, on this device. Never what you type."),
                isOn: Binding(
                    get: { isEnabled },
                    set: {
                        TypingStatsSettings().isEnabled = $0
                        revision += 1
                        refresh()
                    }
                )
            )
            if isEnabled {
                SettingsDivider()
                todayRow
                SettingsDivider()
                weekRow
                SettingsDivider()
                resetRow
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }

    private var todayRow: some View {
        HStack(alignment: .top, spacing: 8) {
            figure(String(localized: "Words today"), "\(summary.today.words)")
            figure(String(localized: "WPM"), summary.today.wordsPerMinute.map(String.init) ?? "–")
            figure(String(localized: "Day streak"), "\(summary.streak)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(HexTheme.textBase)
            Text(title)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// The last seven days' words as bars, today last, with keys today and the best speed.
    private var weekRow: some View {
        let peak = max(1, summary.week.max() ?? 1)
        let days = (0..<7).reversed().map { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) ?? Date() }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(summary.week.enumerated()), id: \.offset) { index, words in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(index == 6 ? HexTheme.textBase : HexTheme.textFaint)
                            .frame(height: max(3, 44 * CGFloat(words) / CGFloat(peak)))
                        Text(days[index], format: .dateTime.weekday(.narrow))
                            .font(.caption2)
                            .foregroundStyle(HexTheme.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(days[index], format: .dateTime.weekday(.wide)))
                    .accessibilityValue(String(localized: "\(words) words"))
                }
            }
            .frame(height: 64, alignment: .bottom)
            Text(weekCaption)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var weekCaption: String {
        let keys = String(localized: "\(summary.today.keys) keys today")
        guard let best = summary.bestWordsPerMinute else { return keys }
        return keys + " · " + String(localized: "Best \(best) words per minute")
    }

    private var resetRow: some View {
        Button {
            confirmingReset = true
        } label: {
            Text("Reset statistics")
                .font(.body)
                .foregroundStyle(HexTheme.danger)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .confirmationDialog("Reset typing statistics?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                TypingStatsSettings().reset()
                refresh()
            }
        }
    }

    private func refresh() {
        summary = TypingStatsSettings().summary
    }
}
