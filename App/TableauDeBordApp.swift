import SwiftUI
import DashCore

@main
struct TableauDeBordApp: App {
    @State private var model = DashModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .preferredColorScheme(scheme)
                .onChange(of: phase, initial: true) { _, new in
                    // .inactive est ignoré : une notification ne doit pas couper la liaison.
                    if new == .active { model.setActive(true) }
                    if new == .background { model.setActive(false) }
                    UIApplication.shared.isIdleTimerDisabled = new == .active
                }
        }
    }

    private var scheme: ColorScheme? {
        switch model.config.appearance {
        case .auto: return nil
        case .day: return .light
        case .night: return .dark
        case .lights: return model.lightsOn ? .dark : .light
        }
    }
}

struct RootView: View {
    @Bindable var model: DashModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let u = min(geo.size.width / Look.size.width, geo.size.height / Look.size.height)
            let look = Look(u: u, dark: scheme == .dark, mode: model.config.colorMode, accent: model.config.accent)
            ZStack {
                look.background
                if model.source == nil {
                    WelcomeView(model: model)
                } else {
                    DashboardView(model: model)
                        .frame(width: Look.size.width * u, height: Look.size.height * u)
                    Color.black.opacity(model.isDimmed && !model.isEditing ? 1 - Double(model.config.dimLevel) / 100 : 0)
                        .animation(.easeInOut(duration: 1.5), value: model.isDimmed)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .environment(\.look, look)
        }
        .ignoresSafeArea()
    }
}

struct WelcomeView: View {
    @Environment(\.look) private var look
    let model: DashModel

    var body: some View {
        VStack(spacing: 14) {
            Text("Tableau de bord").font(.title.weight(.medium)).foregroundStyle(look.text)
            Text("Affiche les données du S3XY Commander, en lecture seule.")
                .foregroundStyle(look.muted)
            HStack(spacing: 12) {
                Button("Connecter ma voiture") { model.source = .car }.buttonStyle(.borderedProminent)
                Button("Essayer la simulation") { model.source = .simulation }.buttonStyle(.bordered)
            }
            .controlSize(.large)
            .padding(.top, 10)
        }
        .padding()
    }
}
