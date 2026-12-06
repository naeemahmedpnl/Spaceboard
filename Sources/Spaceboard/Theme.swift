import SwiftUI
import SpaceboardCore

enum Theme {
    static let accent = Color(red: 0.93, green: 0.42, blue: 0.29)
    static let canvas = Color(red: 0.075, green: 0.078, blue: 0.09)
    static let card = Color.white.opacity(0.05)
    static let stroke = Color.white.opacity(0.08)
    static let radius: CGFloat = 14

    static let tilePalette: [Color] = [
        Color(red: 0.42, green: 0.40, blue: 0.95), Color(red: 0.20, green: 0.62, blue: 0.86),
        Color(red: 0.16, green: 0.70, blue: 0.62), Color(red: 0.95, green: 0.62, blue: 0.22),
        Color(red: 0.90, green: 0.38, blue: 0.48), Color(red: 0.62, green: 0.45, blue: 0.85),
        Color(red: 0.45, green: 0.66, blue: 0.30), Color(red: 0.85, green: 0.50, blue: 0.30),
    ]
}

extension RecipeGroup {
    var color: Color {
        switch self {
        case .xcode: return Color(red: 0.30, green: 0.55, blue: 0.98)
        case .android: return Color(red: 0.36, green: 0.78, blue: 0.45)
        case .gradle: return Color(red: 0.20, green: 0.72, blue: 0.75)
        case .flutter: return Color(red: 0.55, green: 0.45, blue: 0.98)
        case .node: return Color(red: 0.95, green: 0.78, blue: 0.25)
        case .packages: return Color(red: 0.80, green: 0.40, blue: 0.85)
        case .apps: return Color(red: 0.95, green: 0.40, blue: 0.50)
        case .large: return Color(red: 0.95, green: 0.50, blue: 0.30)
        case .system: return Color(white: 0.65)
        }
    }
}

/// The large icon tile in group headers.
struct GroupGlyph: View {
    var group: RecipeGroup
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: group.symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(group.color)
            .frame(width: size, height: size)
            .background(group.color.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

extension SafetyLevel {
    var color: Color {
        switch self {
        case .safe: return .green
        case .redownload: return .blue
        case .review: return .orange
        case .manual: return .gray
        }
    }
}

func bytes(_ b: Int64) -> String { ByteText.string(b) }

func relativeDate(_ d: Date?) -> String {
    guard let d else { return "" }
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .full
    return f.localizedString(for: d, relativeTo: Date())
}

// MARK: - Shared pieces

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Theme.stroke))
    }
}

struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow.uppercased()).font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(Theme.accent)
            Text(title).font(.system(size: 28, weight: .bold, design: .rounded))
            Text(subtitle).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SafetyBadge: View {
    var level: SafetyLevel
    var body: some View {
        Label(level.title, systemImage: level.symbol)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(level.color)
            .background(level.color.opacity(0.12), in: Capsule())
    }
}

struct Chip: View {
    var text: String
    var symbol: String
    var color: Color = .secondary
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.1), in: Capsule())
    }
}

/// A horizontal bar split by safety level.
struct SafetyBar: View {
    var parts: [(SafetyLevel, Int64)]
    var body: some View {
        GeometryReader { g in
            let total = max(parts.reduce(0) { $0 + $1.1 }, 1)
            HStack(spacing: 2) {
                ForEach(parts.filter { $0.1 > 0 }, id: \.0) { level, size in
                    level.color.opacity(0.8)
                        .frame(width: max(g.size.width * CGFloat(size) / CGFloat(total) - 2, 2))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 6)
        .background(Color.primary.opacity(0.06), in: Capsule())
    }
}

struct DiskMeter: View {
    var disk: DiskInfo
    var height: CGFloat = 12
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [Theme.accent, disk.usedFraction > 0.9 ? .red : Theme.accent.opacity(0.7)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: g.size.width * disk.usedFraction)
            }
        }
        .frame(height: height)
    }
}

struct EmptyState: View {
    var symbol: String
    var title: String
    var message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 36)).foregroundStyle(Theme.accent.opacity(0.8))
            Text(title).font(.title3.weight(.semibold))
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
}
