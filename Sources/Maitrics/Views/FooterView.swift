import SwiftUI
import MaitricsCore

struct FooterView: View {
    let lastRefresh: Date?
    let refreshMode: RefreshMode

    var body: some View {
        HStack {
            Text("\(updatedText) · \(refreshText)")
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .focusable(false)
        }
        .font(.system(size: 11))
        .foregroundColor(Theme.muted)
        .padding(.horizontal, 20)
    }

    private var updatedText: String {
        guard let lastRefresh else { return "Not updated yet" }
        return Date().timeIntervalSince(lastRefresh) < 5 ? "Updated just now" : "Updated \(Formatting.timeAgo(lastRefresh))"
    }

    private var refreshText: String {
        switch refreshMode {
        case .adaptive: return "Auto-refresh adaptive"
        case .manual: return "Auto-refresh off"
        default: return "Auto-refresh every \(refreshMode.rawValue)"
        }
    }
}
