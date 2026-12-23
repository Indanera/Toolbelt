import SwiftUI

struct AwakeMenuView: View {
    @ObservedObject var tool: AwakeTool

    private static let presets: [(title: String, minutes: Int?)] = [
        ("15m", 15), ("30m", 30), ("1h", 60), ("2h", 120), ("4h", 240), ("8h", 480), ("∞", nil),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: tool.isActive ? "sun.max.fill" : "moon.zzz.fill")
                    .font(.system(size: 17)).frame(width: 24)
                    .foregroundStyle(tool.isActive ? .yellow : .secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Keep Awake").font(.system(size: 13, weight: .semibold))
                    Text(status).font(.system(size: 11).monospacedDigit()).lineLimit(1)
                        .foregroundStyle(tool.message == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                }
                Spacer()
                Toggle("Keep Awake", isOn: Binding(
                    get: { tool.isActive }, set: { $0 ? tool.activate() : tool.deactivate() }))
                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            HStack(spacing: 4) {
                ForEach(Self.presets, id: \.title) { preset in
                    let isChosen = preset.minutes == nil
                        ? tool.isUnlimited : !tool.isUnlimited && tool.minutes == preset.minutes
                    Button { tool.activate(minutes: preset.minutes) } label: {
                        Text(preset.title).font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity, minHeight: 22)
                            .foregroundStyle(isChosen ? Color.white : Color.primary)
                            .background(isChosen ? Color.accentColor : Color.primary.opacity(0.1),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.minutes == nil ? "No time limit" : preset.title)
                }
            }
            HStack(spacing: 6) {
                Text("Time").font(.system(size: 12))
                Spacer()
                Stepper("\(tool.minutes / 60) h", onIncrement: { tool.adjust(by: 60) },
                        onDecrement: { tool.adjust(by: -60) })
                Stepper("\(tool.minutes % 60) min", onIncrement: { tool.adjust(by: 5) },
                        onDecrement: { tool.adjust(by: -5) })
            }
            .font(.system(size: 12).monospacedDigit()).controlSize(.small)
            HStack {
                Text("Eco: minimum brightness").font(.system(size: 12))
                Spacer()
                Toggle("Eco", isOn: Binding(get: { tool.isEco }, set: { tool.setEco($0) }))
                    .toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minWidth: 270, maxWidth: .infinity)
    }

    private var status: String {
        if let message = tool.message { return message }
        guard tool.isActive else { return "Off" }
        guard let end = tool.endDate else { return "On, no time limit" }
        let seconds = max(0, Int(tool.remaining.rounded(.up)))
        let left = String(format: "%d:%02d:%02d", seconds / 3600, seconds % 3600 / 60, seconds % 60)
        return "\(left) left, until \(end.formatted(date: .omitted, time: .shortened))"
    }
}
