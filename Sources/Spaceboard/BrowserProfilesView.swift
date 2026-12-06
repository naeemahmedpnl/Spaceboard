import SwiftUI
import SpaceboardCore

struct BrowserProfilesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(eyebrow: "Browser Profiles", title: "What your browser profiles hold",
                           subtitle: "See which browser profiles take space and what's inside them.")
                HStack {
                    if model.loadingProfiles {
                        ProgressView().controlSize(.small)
                        Text("Reading Chrome, Brave, Edge, Arc, Vivaldi and Firefox.").foregroundStyle(.secondary)
                    } else {
                        Button { model.loadProfiles() } label: {
                            Label(model.profiles == nil ? "Measure Profiles" : "Measure Again", systemImage: "person.crop.rectangle.stack")
                        }
                        .buttonStyle(.borderedProminent).tint(Theme.accent)
                    }
                }
                if let profiles = model.profiles {
                    if profiles.isEmpty {
                        Card { EmptyState(symbol: "person.crop.rectangle.stack", title: "No browser profiles",
                                          message: "No Chromium or Firefox profiles were found.") }
                    } else {
                        ForEach(profiles) { ProfileCard(profile: $0) }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1000, alignment: .leading)
        }
        .background(Theme.canvas)
        .navigationTitle("Browser Profiles")
        .onAppear { if model.profiles == nil { model.loadProfiles() } }
    }
}

struct ProfileCard: View {
    @EnvironmentObject var model: AppModel
    var profile: BrowserProfile

    private func color(_ k: ProfilePart.Kind) -> Color {
        switch k {
        case .cache: return .green
        case .siteData: return .orange
        case .extensions: return Theme.accent
        case .history: return .blue
        case .other: return .gray
        }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(profile.browser) · \(profile.name)").font(.headline)
                        Text(profile.email ?? profile.folder).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(bytes(profile.size)).font(.title3.weight(.bold)).monospacedDigit()
                }
                GeometryReader { g in
                    let total = max(profile.parts.reduce(0) { $0 + $1.size }, 1)
                    HStack(spacing: 2) {
                        ForEach(profile.parts.filter { $0.size > 0 }) { p in
                            color(p.kind).opacity(0.8).frame(width: max(g.size.width * CGFloat(p.size) / CGFloat(total) - 2, 2))
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 8)
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                    ForEach(profile.parts.filter { $0.size > 0 }) { p in
                        GridRow {
                            Circle().fill(color(p.kind)).frame(width: 8, height: 8)
                            Text(p.kind.title).font(.callout)
                            Text(p.kind.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Text(bytes(p.size)).font(.callout).monospacedDigit().gridColumnAlignment(.trailing)
                        }
                    }
                }
                HStack {
                    Text("Website files are cleaned from Browsers in the sidebar. To free all of it, remove this profile from \(profile.browser)'s profile menu.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Show in Finder") { model.reveal([profile.url]) }.controlSize(.small)
                }
            }
        }
    }
}
