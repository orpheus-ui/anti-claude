import SwiftUI
#if SWIFT_PACKAGE
import GuardCore
#endif

struct DesktopTimeZonePicker: View {
    private enum Scope: Equatable {
        case browse, canada, region(String)

        var title: String {
            switch self {
            case .browse: return "Desktop timezone"
            case .canada: return "Canada"
            case .region(let region): return region.replacingOccurrences(of: "_", with: " ")
            }
        }
    }

    let selection: DesktopTimeZone?
    let onClose: () -> Void
    let onSelect: (DesktopTimeZone) -> Void
    let onMatch: () -> Void

    @State private var scope = Scope.browse
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelBackHeader(title: scope.title, action: goBack)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search all timezones", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                if !query.isEmpty {
                    Button {
                        query = ""
                        searchFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(8)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))

            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        Color.clear.frame(height: 0).id("top")
                        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            browse
                        } else {
                            let matches = DesktopTimeZone.search(query)
                            if matches.isEmpty {
                                Text("No matching timezones")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .padding(9)
                            }
                            ForEach(matches) { zone in
                                option(zone, showRegion: true)
                            }
                        }
                    }
                    .padding(.trailing, 4)
                }
                .onChange(of: scope) { _, _ in scroll.scrollTo("top", anchor: .top) }
                .onChange(of: query) { _, _ in scroll.scrollTo("top", anchor: .top) }
            }
        }
    }

    @ViewBuilder private var browse: some View {
        switch scope {
        case .browse:
            option(.system, subtitle: "Use this Mac’s setting", symbol: "laptopcomputer")
            Button(action: onMatch) {
                PanelRow(title: "Match with VPN", subtitle: "Estimate from the VPN exit", symbol: "network",
                         selected: selection == nil, opensPage: false)
            }
            .buttonStyle(PanelRowStyle())
            Divider().padding(.vertical, 5)
            Button { scope = .canada } label: {
                PanelRow(title: "Canada", subtitle: "City presets", symbol: "mappin.and.ellipse")
            }
            .buttonStyle(PanelRowStyle())
            ForEach(DesktopTimeZone.regions.filter { $0 != "UTC" }, id: \.self) { region in
                Button { scope = .region(region) } label: {
                    PanelRow(title: Scope.region(region).title)
                }
                .buttonStyle(PanelRowStyle())
            }
            if let utc = DesktopTimeZone(identifier: "UTC") { option(utc) }
        case .canada:
            ForEach(DesktopTimeZone.canada) { option($0) }
        case .region(let region):
            ForEach(DesktopTimeZone.inRegion(region)) { option($0) }
        }
    }

    private func option(_ zone: DesktopTimeZone, showRegion: Bool = false,
                        subtitle: String? = nil, symbol: String? = nil) -> some View {
        Button { onSelect(zone) } label: {
            PanelRow(title: zone.label, subtitle: subtitle, symbol: symbol,
                     value: showRegion && zone.identifier != "UTC" ? zone.region : nil,
                     selected: selection == zone, opensPage: false)
        }
        .buttonStyle(PanelRowStyle())
    }

    private func goBack() {
        if scope == .browse {
            onClose()
        } else {
            scope = .browse
            query = ""
            searchFocused = false
        }
    }
}
