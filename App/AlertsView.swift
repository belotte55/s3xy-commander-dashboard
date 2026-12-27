import SwiftUI
import DashCore

struct AlertsView: View {
    @Bindable var model: DashModel
    @State private var confirmsReset = false

    var body: some View {
        Form {
            Section {
                Picker("Son", selection: $model.config.alertSound) { ForEach(AlertSound.allCases) { Text($0.title).tag($0) } }
                    .onChange(of: model.config.alertSound) { _, new in model.player.play(new) }
                Button("Écouter") { model.player.play(model.config.alertSound) }
            } footer: { Text("Le son sort même en mode silencieux et baisse un instant la musique de l'iPhone.") }
            Section {
                ForEach($model.config.alerts) { $rule in
                    NavigationLink { AlertEditor(rule: $rule, model: model) } label: { row(rule) }
                }
                .onDelete { model.config.alerts.remove(atOffsets: $0) }
                Menu {
                    ForEach(AlertMetric.allCases) { metric in
                        Button(metric.title) { add(metric) }
                    }
                } label: { Label("Ajouter une alerte", systemImage: "plus") }
            } header: { Text("Seuils") } footer: {
                Text("Chaque seuil colore l'info concernée. Bandeau, son et vibration se règlent un par un. Glisse vers la gauche pour supprimer.")
            }
            Section {
                Button("Revenir aux alertes d'origine", role: .destructive) { confirmsReset = true }
                    .confirmationDialog("Remplacer tes alertes ?", isPresented: $confirmsReset, titleVisibility: .visible) {
                        Button("Remplacer", role: .destructive) { model.config.alerts = AlertRule.defaults }
                    }
            }
        }
        .navigationTitle("Alertes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ rule: AlertRule) -> some View {
        HStack {
            Circle().fill(Look().color(rule.isCritical ? .critical : .warning)!).frame(width: 11, height: 11)
            Text(rule.text)
            Spacer()
            Group {
                if rule.showsBanner { Image(systemName: "text.bubble") }
                if rule.plays { Image(systemName: "speaker.wave.2") }
                if rule.vibrates { Image(systemName: "iphone.radiowaves.left.and.right") }
                if !rule.isOn { Text("Coupée") }
            }
            .foregroundStyle(.secondary)
        }
        .opacity(rule.isOn ? 1 : 0.5)
    }

    private func add(_ metric: AlertMetric) {
        let b = metric.bounds
        let middle = ((b.lowerBound + b.upperBound) / 2 / metric.step).rounded() * metric.step
        model.config.alerts.append(AlertRule(metric, middle, banner: true))
    }
}

private struct AlertEditor: View {
    @Binding var rule: AlertRule
    let model: DashModel

    var body: some View {
        Form {
            Toggle("Active", isOn: $rule.isOn)
            Picker("Prévenir quand la valeur est", selection: $rule.isBelow) {
                Text("sous le seuil").tag(true)
                Text("au-dessus du seuil").tag(false)
            }
            Section("Seuil") {
                Stepper(value: $rule.threshold, in: rule.metric.bounds, step: rule.metric.step) {
                    Text("\(Reading.number(rule.threshold, rule.metric.digits)) \(rule.metric.unit)").monospacedDigit()
                }
                Slider(value: $rule.threshold, in: rule.metric.bounds, step: rule.metric.step) { Text("Seuil") }
            }
            Section("Signal") {
                Picker("Couleur", selection: $rule.isCritical) { Text("Orange").tag(false); Text("Rouge").tag(true) }
                Toggle("Bandeau", isOn: $rule.showsBanner)
                Toggle("Son", isOn: $rule.plays)
                Toggle("Vibration", isOn: $rule.vibrates)
                Button("Essayer") {
                    if rule.plays { model.player.play(model.config.alertSound) }
                    if rule.vibrates { model.player.vibrate(critical: rule.isCritical) }
                }
                .disabled(!rule.plays && !rule.vibrates)
            }
        }
        .navigationTitle(rule.metric.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
