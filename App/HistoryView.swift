import SwiftUI
import DashCore

struct HistoryView: View {
    let model: DashModel
    @AppStorage("historyDays") private var days = 30
    @State private var file: URL?

    private var since: Date? { days == 0 ? nil : Date(timeIntervalSinceNow: -Double(days) * 86_400) }

    var body: some View {
        let log = model.log, config = model.config, since = since
        let sum = log.summary(since: since, config)
        List {
            Section {
                Picker("Période", selection: $days) {
                    Text("7 jours").tag(7); Text("30 jours").tag(30); Text("1 an").tag(365); Text("Tout").tag(0)
                }
                .pickerStyle(.segmented).labelsHidden()
                LabeledContent("Distance", value: "\(Reading.number(sum.distance)) km · \(sum.trips) trajet\(sum.trips > 1 ? "s" : "")")
                LabeledContent("Consommation", value: "\(Reading.number(sum.energy, 1)) kWh" + (sum.consumption.map { " · \(Reading.number($0, 1)) kWh/100" } ?? ""))
                LabeledContent("Rechargé", value: "\(Reading.number(sum.charged, 1)) kWh · \(sum.charges) charge\(sum.charges > 1 ? "s" : "")")
                LabeledContent("Coût des trajets", value: sum.cost.map { money($0) + (sum.costPer100.map { " · \(money($0))/100 km" } ?? "") } ?? "Tarif à régler")
            } footer: {
                Text(model.source == .simulation
                     ? "Exemples inventés pour la simulation. Ton véritable historique n'est pas touché."
                     : "Un trajet est enregistré quand l'app est ouverte. Une charge faite app fermée est retrouvée grâce au compteur de la voiture.")
            }
            Section("Trajets") {
                let trips = log.trips.filter { t in since.map { t.end >= $0 } ?? true }
                if let t = log.currentTrip { tripRow(t, isCurrent: true) }
                ForEach(trips.reversed()) { tripRow($0) }
                    .onDelete { i in let all = Array(trips.reversed()); model.editLog { log in i.forEach { log.removeTrip(all[$0].id) } } }
                if trips.isEmpty, log.currentTrip == nil { Text("Aucun trajet sur cette période").foregroundStyle(.secondary) }
            }
            Section("Charges") {
                let charges = log.charges.filter { c in since.map { c.end >= $0 } ?? true }
                ForEach(charges.reversed()) { c in
                    NavigationLink { ChargeDetail(model: model, id: c.id) } label: { chargeRow(c, config) }
                }
                .onDelete { i in let all = Array(charges.reversed()); model.editLog { log in i.forEach { log.removeCharge(all[$0].id) } } }
                if charges.isEmpty { Text("Aucune charge sur cette période").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Historique")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if let file { ShareLink(item: file) { Label("Exporter en CSV", systemImage: "square.and.arrow.up") } } }
        .task(id: log.trips.count + log.charges.count) { file = export(log.csv(config)) }
    }

    private func export(_ text: String) -> URL? {
        let url = URL.temporaryDirectory.appendingPathComponent("Historique Tesla.csv")
        // Marque d'encodage : sans elle, Excel abîme les accents.
        return (try? Data(("\u{FEFF}" + text).utf8).write(to: url)) == nil ? nil : url
    }

    private func money(_ v: Double) -> String { "\(Reading.number(v, 2)) \(model.config.currency.rawValue)" }

    private func tripRow(_ t: TripRecord, isCurrent: Bool = false) -> some View {
        line("car.side", isCurrent ? "En cours" : t.start.formatted(.dateTime.weekday().day().month().hour().minute()),
             "\(Reading.number(t.distance, 1)) km · \(Reading.minutes(t.duration))" + socs(t.startSoc, t.endSoc),
             t.consumption.map { "\(Reading.number($0, 1)) kWh/100" } ?? "", "\(Reading.number(t.energy, 1)) kWh")
    }

    private func chargeRow(_ c: ChargeRecord, _ config: DashConfig) -> some View {
        line(c.isFast ? "bolt.fill" : "powerplug", c.end.formatted(.dateTime.weekday().day().month().hour().minute()),
             (c.isPartial ? "App fermée, durée inconnue" : "\(Reading.minutes(c.end.timeIntervalSince(c.start))) · max \(Reading.number(c.peak)) kW") + socs(c.startSoc, c.endSoc),
             "\(Reading.number(c.energy, 1)) kWh", c.cost(config).map(money) ?? "")
    }

    private func socs(_ a: Double?, _ b: Double?) -> String {
        guard let a, let b else { return "" }
        return " · \(Reading.number(a)) → \(Reading.number(b)) %"
    }

    private func line(_ icon: String, _ title: String, _ detail: String, _ value: String, _ note: String) -> some View {
        HStack {
            Image(systemName: icon).frame(width: 30).foregroundStyle(.secondary)
            VStack(alignment: .leading) { Text(title); Text(detail).font(.footnote).foregroundStyle(.secondary) }
            Spacer()
            VStack(alignment: .trailing) { Text(value); Text(note).font(.footnote).foregroundStyle(.secondary) }.monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ChargeDetail: View {
    let model: DashModel
    let id: UUID

    var body: some View {
        if let c = model.log.charges.first(where: { $0.id == id }) {
            Form {
                LabeledContent("Énergie dans la batterie", value: "\(Reading.number(c.energy, 1)) kWh")
                LabeledContent("Type", value: c.isFast ? "Borne rapide" : "Prise ou borne lente")
                LabeledContent("Coût", value: c.cost(model.config).map { "\(Reading.number($0, 2)) \(model.config.currency.rawValue)" } ?? "Tarif à régler")
                Section {
                    PriceField(title: "Prix du kWh", currency: model.config.currency, value: Binding(
                        get: { c.price ?? 0 }, set: { new in model.editLog { $0.setPrice(new > 0 ? new : nil, for: id) } }))
                } footer: { Text("Laisse 0 pour garder ton tarif habituel.") }
            }
            .navigationTitle(c.end.formatted(date: .abbreviated, time: .shortened))
        }
    }
}

struct PriceField: View {
    let title: String
    let currency: Currency
    @Binding var value: Double

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField("0", value: $value, format: .number.precision(.fractionLength(0...4)))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                Text("\(currency.rawValue)/kWh").foregroundStyle(.secondary)
            }
        }
    }
}
