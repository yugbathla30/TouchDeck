import SwiftUI
import TouchDeckSystem

struct MainView: View {
    @Bindable var model: AppModel
    var actions: SetupFileActions

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { model.destination }, set: { if let d = $0 { model.destination = d } })) {
                ForEach(Destination.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 196, max: 240)
        } detail: {
            Group {
                switch model.destination {
                case .overview: OverviewView(model: model)
                case .studio: StudioView(model: model)
                case .actions: ActionsView(model: model)
                case .profiles: ProfilesView(model: model)
                case .settings: SettingsView(model: model, actions: actions)
                }
            }
            .frame(minWidth: 780, minHeight: 540)
        }
        .environment(model)
        .frame(minWidth: 1000, minHeight: 620)
        .background { if model.inputStatus == .running(.window) { WindowTouches(runtime: model.runtime) } }
    }
}

/// Catches touches through AppKit while this window is in front, for a macOS where the
/// private framework is gone.
private struct WindowTouches: NSViewRepresentable {
    var runtime: GestureRuntime
    func makeNSView(context: Context) -> NSView { runtime.windowTouchView }
    func updateNSView(_ view: NSView, context: Context) {}
}
