import SwiftUI
import DashCore

extension ComplicationSize {
    var size: CGSize {
        switch self {
        case .small: return CGSize(width: 66, height: 88)
        case .wide: return CGSize(width: 140, height: 88)
        case .large: return CGSize(width: 140, height: 186)
        case .text, .corner: return CGSize(width: 140, height: 64)
        }
    }
}

struct ComplicationView: View {
    @Environment(\.look) private var look
    let item: Complication
    let size: ComplicationSize
    let now: Snapshot
    var tiles = TileStyle.filled

    private var state: CarState { now.state }
    private var trip: Trip { now.trip }
    private var history: [Double] { now.history }
    private var u: CGFloat { look.u }
    private var reading: Reading { item.reading(now) }
    private var level: Level { now.level(item) }
    private var tint: Color { look.color(level) ?? look.color(item.family) }

    var body: some View {
        content
            .frame(width: size.size.width * u, height: size.size.height * u)
            .background {
                if size != .small, item != .blank {
                    switch tiles {
                    case .filled: RoundedRectangle(cornerRadius: 16 * u).fill(look.tile)
                    case .outline: RoundedRectangle(cornerRadius: 16 * u).strokeBorder(look.line, lineWidth: 1.5 * u)
                    case .plain: EmptyView()
                    }
                }
            }
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        switch size {
        case _ where item == .blank: Color.clear
        case .small: small
        case .text, .corner: VStack(spacing: 0) { ValueText(reading: reading, level: level); Caption(item.title(now)) }
        case .wide: wide.padding(.horizontal, 12 * u)
        case .large: large.padding(.horizontal, 12 * u).padding(.vertical, 12 * u)
        }
    }

    // MARK: - Ronde

    /// Flèche et distance dans l'anneau, qui se vide à l'approche.
    private var smallTurn: some View {
        VStack(spacing: 4 * u) {
            ZStack {
                Arc(start: 135, sweep: 270).stroke(look.line, style: StrokeStyle(lineWidth: 5 * u, lineCap: .round))
                if let fraction = reading.fraction {
                    Arc(start: 135, sweep: 270 * max(0.01, fraction)).stroke(tint, style: StrokeStyle(lineWidth: 5 * u, lineCap: .round))
                }
                VStack(spacing: 0) {
                    if let turn = now.turn {
                        TurnIcon(turn: turn, size: 16, weight: .bold).foregroundStyle(tint)
                            .frame(height: 18 * u)
                    }
                    // Sous l'anneau, la sortie prend la place de l'unité.
                    Text(now.turn?.exit == nil ? reading.value : "\(reading.value) \(reading.unit)").font(.system(size: 19 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                        .lineLimit(1).minimumScaleFactor(0.6).frame(width: 42 * u)
                }
                .offset(y: -2 * u)
            }
            .frame(width: 56 * u, height: 56 * u)
            Caption(now.turn == nil ? item.shortTitle : now.turn?.exit != nil ? now.turn!.title : reading.unit == "m" ? "mètres" : "km")
        }
        .accessibilityLabel(item.title)
    }

    @ViewBuilder private var small: some View { if item == .turnDistance { smallTurn } else { ring } }

    private var ring: some View {
        VStack(spacing: 4 * u) {
            ZStack {
                Arc(start: 135, sweep: 270)
                    .stroke(look.line, style: StrokeStyle(lineWidth: 5 * u, lineCap: .round))
                if let fraction = reading.fraction {
                    Arc(start: 135, sweep: 270 * max(0.01, fraction))
                        .stroke(tint, style: StrokeStyle(lineWidth: 5 * u, lineCap: .round))
                }
                Text(reading.value + (reading.fraction == nil ? "" : compactUnit))
                    .font(.system(size: (reading.value.count > 3 ? 18 : 21) * u, weight: .medium)).monospacedDigit()
                    .foregroundStyle(look.color(level) ?? look.text).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: 44 * u)
            }
            .frame(width: 56 * u, height: 56 * u)
            .overlay(alignment: .bottom) {
                if item == .phone, now.phone?.isPlugged == true {
                    Image(systemName: "bolt.fill").font(.system(size: 13 * u)).foregroundStyle(tint)
                }
            }
            Caption(item.shortTitle)
        }
    }

    private var compactUnit: String {
        switch reading.unit {
        case "%": return "%"
        case "°C": return "°"
        default: return ""
        }
    }

    // MARK: - Large

    @ViewBuilder private var wide: some View {
        switch item {
        case .clock:
            TimelineView(.everyMinute) { context in
                VStack(spacing: 2 * u) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 32 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                    Caption(context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                }
            }
        case .power:
            VStack(alignment: .leading, spacing: (now.powerMax == nil ? 4 : 0) * u) {
                Caption(item.title)
                HStack(spacing: 6 * u) {
                    ValueText(reading: reading, size: 24).frame(width: 64 * u, alignment: .leading)
                    PowerCurve(values: history)
                }
                .frame(height: (now.powerMax == nil ? 40 : 33) * u)
                if let high = now.powerMax { Caption("Max \(Reading.number(high)) kW") }
            }
        case .tilt:
            TiltView(now: now).frame(maxWidth: .infinity, alignment: .leading)
        case .per100:
            block { Caption(trip.consumption.map { "Trajet : \(Reading.number($0, 1))" } ?? "Trajet : \(Reading.missing)") }
        case .chargeTo80:
            block { Caption("Estimation") }
        case .chargeEnd:
            VStack(alignment: .leading, spacing: 3 * u) {
                Caption(item.title(now))
                Text(endTime).font(.system(size: 28 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Caption(timeLeft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .journey:
            VStack(alignment: .leading, spacing: 4 * u) {
                Caption(state.destination ?? noTrip)
                ValueText(reading: reading, size: 26)
                Bar(fraction: now.journey.fraction ?? 0, tint: tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .trend:
            VStack(alignment: .leading, spacing: 4 * u) {
                Caption("kWh/100 · \(now.trendMinutes) min")
                HStack(spacing: 6 * u) {
                    Text(reading.value).font(.system(size: 24 * u, weight: .medium)).monospacedDigit()
                        .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: 50 * u, alignment: .leading)
                    Sparkline(values: now.trend.points(minutes: now.trendMinutes), tint: tint)
                }
                .frame(height: 40 * u)
            }
        case .realRange:
            block { Caption("Affichée : \(state.range.map { Reading.number($0) } ?? Reading.missing)") }
        case .batteryPrep: block { Caption(prep) }
        case .media: MediaView(media: state.media, progress: songFraction)
        case .cellBalance: block { Caption(state.cellTempSpread.map { "\(Reading.number($0)) °C d'écart" } ?? Reading.missing) }
        case .regenTrip: block { Caption(regenDetail(trip.regen, now.tripRegenShare)) }
        case .regenLifetime: block { Caption(regenDetail(state.regenTotal, now.lifetimeRegenShare, digits: 0)) }
        case .handsOn: words(state.handsOn?.title, 22, "steeringwheel") { EmptyView() }
        case .autopilot: words(state.autopilotTitle, 22, nil) { FollowBars(distance: state.followDistance, tint: tint) }
        case .brakes: block { Caption("Av. \(axle(now.brakes?.frontLeft, now.brakes?.frontRight)) · arr. \(axle(now.brakes?.rearLeft, now.brakes?.rearRight))") }
        case .torqueSplit: TorqueView(now: now, tint: tint)
        case .phone:
            VStack(alignment: .leading, spacing: 4 * u) {
                Caption(item.title)
                ValueText(reading: reading, size: 24, level: level)
                Caption(now.phone?.status ?? "Rien reçu")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .coolant: block { Caption("Visée : \(degrees(now.coolantTarget))") }
        case .fastCharge:
            VStack(alignment: .leading, spacing: 5 * u) {
                Caption(item.title)
                HStack(alignment: .firstTextBaseline, spacing: 4 * u) {
                    figure("Volts", now.chargerVolts.map { Reading.number($0) })
                    figure("Amp.", now.chargerAmps.map { Reading.number($0) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .songProgress:
            VStack(alignment: .leading, spacing: 5 * u) {
                Caption(state.media?.title ?? "Pas de musique")
                HStack(alignment: .firstTextBaseline) {
                    ValueText(reading: reading, size: 24)
                    Spacer(minLength: 0)
                    Caption(state.songDuration.map(Reading.clock) ?? "Rien reçu")
                }
                Bar(fraction: songFraction ?? 0, tint: tint)
            }
        case .altitude: block { Caption(now.place?.altitude == nil ? now.placeStatus : "+\(Reading.number(now.climb.up)) m") }
        case .climb:
            VStack(alignment: .leading, spacing: 5 * u) {
                Caption("Dénivelé · m")
                HStack(alignment: .firstTextBaseline, spacing: 4 * u) {
                    figure("Montée", Reading.number(now.climb.up)); figure("Desc.", Reading.number(now.climb.down))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .compass:
            HStack(spacing: 8 * u) {
                CompassDial(heading: now.place?.heading, tint: tint).frame(width: 58 * u, height: 58 * u)
                if let text = now.compassText {
                    Text(text).font(.system(size: 24 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                        .lineLimit(now.config.compassStyle == .both ? 2 : 1).minimumScaleFactor(0.6)
                } else {
                    Caption(now.place == nil ? now.placeStatus : "En roulant")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .climate:
            VStack(alignment: .leading, spacing: 3 * u) {
                Caption(state.climate.defrost == true ? "Dégivrage" : "Clim")
                Text(onOff(state.climate.isOn)).font(.system(size: 26 * u, weight: .medium)).foregroundStyle(look.text)
                Caption("Sièges \(seat(state.climate.frontLeft)) · \(seat(state.climate.frontRight))")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .lamps:
            LampRow(lit: state.lamps, config: now.config, width: 114, isTile: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        case .gforce: GForceView(now: now).frame(maxWidth: .infinity, alignment: .leading)
        case .cost:
            block { Caption(now.price == nil ? "Tarif à régler" : costPer100) }
        case .chargeAdded:
            block { Caption(Reading.minutes(now.charge.duration)) }
        case .chargeCurve:
            VStack(alignment: .leading, spacing: 4 * u) {
                Caption("Charge")
                HStack(spacing: 6 * u) {
                    ValueText(reading: reading, size: 24).frame(width: 64 * u, alignment: .leading)
                    Sparkline(values: now.charge.curve, tint: tint, fromZero: true)
                }
                .frame(height: 40 * u)
            }
        case .nextTurn:
            TurnView(turn: now.turn, status: now.turnStatus).frame(maxWidth: .infinity, alignment: .leading)
        case .turnDistance:
            VStack(alignment: .leading, spacing: 4 * u) {
                Caption(now.turn == nil ? now.turnStatus : item.title(now))
                HStack(spacing: 7 * u) {
                    if let turn = now.turn {
                        TurnIcon(turn: turn, size: 22).foregroundStyle(tint)
                    }
                    ValueText(reading: reading, size: 28)
                }
                Bar(fraction: reading.fraction ?? 0, tint: tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .arrivalTime: block { Caption(state.minutesToArrival.map { "Dans \(Reading.minutes($0 * 60))" } ?? noTrip) }
        case .arrival:
            block { Caption(state.energyAtArrival.map { "\(Reading.number($0)) % restants" } ?? noTrip) }
        case .wipers:
            VStack(alignment: .leading, spacing: 3 * u) {
                Caption(item.title)
                Text(state.wiperSpeed.map { $0 > 0 ? "En marche" : "Arrêtés" } ?? Reading.missing)
                    .font(.system(size: 22 * u, weight: .medium)).foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.7)
                Caption(state.wiperSpeed.map { $0 > 0 ? "Pluie probable" : "Pas de pluie" } ?? "Rien reçu")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .peakPower, .peakSpeed, .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .peakPackVolts, .peakAuxVolts,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakPowerAvailable, .peakChargePower, .peakPer100, .peakCellSpread, .peakBrakes, .peakCoolant, .peakAltitude, .peakPhone:
            if let metric = item.peak {
                VStack(alignment: .leading, spacing: 5 * u) {
                    Caption(metric == .per100 ? metric.unit : "\(metric.title) · \(metric.unit)")
                    HStack(spacing: 4 * u) {
                        extreme("Max", now.peaks[metric]?.high, metric)
                        if metric.hasLow { extreme(metric.lowTitle, now.peaks[metric]?.low, metric) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            block { if let fraction = reading.fraction { Bar(fraction: fraction, tint: tint) } }
        }
    }

    private var songFraction: Double? {
        state.songDuration.flatMap { total in state.songElapsed.map { $0 / total } }
    }

    /// Le % en petit sous les kWh, ou l'inverse.
    private func regenDetail(_ energy: Double?, _ share: Double?, digits: Int = 1) -> String {
        now.config.regenInPercent ? energy.map { "\(Reading.number($0, digits)) kWh" } ?? Reading.missing
            : share.map { "\(Reading.number($0)) % récupérés" } ?? Reading.missing
    }

    private func degrees(_ v: Double?) -> String { v.map { "\(Reading.number($0)) °C" } ?? Reading.missing }
    private func axle(_ a: Double?, _ b: Double?) -> String { [a, b].compactMap { $0 }.max().map { "\(Reading.number($0))°" } ?? Reading.missing }

    /// État en toutes lettres.
    private func words(_ text: String?, _ size: CGFloat, _ icon: String?, @ViewBuilder _ detail: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6 * u) {
            HStack(spacing: 5 * u) {
                if let icon { Image(systemName: icon).font(.system(size: 16 * u)).foregroundStyle(look.muted) }
                Caption(item.title)
            }
            Text(text ?? Reading.missing).font(.system(size: size * u, weight: .medium))
                .foregroundStyle(look.color(level) ?? look.text).lineLimit(1).minimumScaleFactor(0.6)
            detail()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func figure(_ label: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value ?? Reading.missing).font(.system(size: 25 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            Caption(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Distingue « pas d'itinéraire » de « la voiture n'envoie rien ».
    private var noTrip: String { state.knowsNavigation ? "Pas de trajet" : "Rien reçu" }

    private func extreme(_ label: String, _ value: Double?, _ metric: PeakMetric) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value.map { Reading.number($0, metric.digits) } ?? Reading.missing)
                .font(.system(size: 25 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            Caption(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func extremes(_ metric: PeakMetric) -> String? {
        now.peaks[metric].map { span in
            let high = Reading.number(span.high, metric.digits)
            return metric.hasLow ? "\(Reading.number(span.low, metric.digits)) / \(high)" : high
        }
    }

    private var prep: String {
        if state.heating == true { return "Chauffe en cours" }
        guard let temp = state.cellTemp else { return Reading.missing }
        let missing = Double(now.config.prepTemp) - temp
        return missing <= 0 ? "Prête à charger" : "Encore \(Reading.number(missing)) °C"
    }

    private var costPer100: String {
        guard let price = now.price, let per100 = trip.consumption else { return "Trop court" }
        return "\(Reading.number(per100 * price, 2)) \(now.config.currency.rawValue)/100"
    }

    private func onOff(_ v: Bool?) -> String { v.map { $0 ? "Marche" : "Arrêt" } ?? Reading.missing }
    private func seat(_ v: Int?) -> String { v.map(String.init) ?? Reading.missing }

    private var endTime: String {
        if let soc = state.soc, soc >= Double(now.chargeTarget) { return "Atteint" }
        return ChargeSession.end(at: Double(now.chargeTarget), state, from: .now)?
            .formatted(.dateTime.hour().minute()) ?? Reading.missing
    }

    private var timeLeft: String {
        ChargeSession.minutes(to: Double(now.chargeTarget), state).flatMap { $0 > 0 ? "Encore \(Reading.minutes($0 * 60))" : nil }
            ?? "Estimation"
    }

    private func block(@ViewBuilder _ detail: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3 * u) {
            Caption(item.title(now))
            ValueText(reading: reading, size: 26, level: level)
            detail()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Grande

    @ViewBuilder private var large: some View {
        VStack(alignment: .leading, spacing: 6 * u) {
            // La destination, quand elle est connue, dit mieux de quelle arrivée il s'agit.
            if item != .gforce, item != .media {
                Caption(item == .arrival || item == .journey ? state.destination ?? item.title : item.peak?.title ?? item.title)
            }
            switch item {
            case .trip:
                ValueText(reading: reading, size: 30)
                Spacer(minLength: 0)
                row("Durée", Reading.minutes(trip.duration))
                row("kWh/100", trip.consumption.map { Reading.number($0, 1) })
                row("km/h moy.", trip.averageSpeed.map { Reading.number($0) })
            case .batteryDetail:
                ValueText(reading: reading, size: 32, level: level)
                Bar(fraction: reading.fraction ?? 0, tint: tint)
                Spacer(minLength: 0)
                row("Énergie", state.usableEnergy.map { Reading.number($0, 1) })
                row("Capacité", state.capacity.map { Reading.number($0, 1) })
                row("Santé", state.health.map { "\(Reading.number($0)) %" })
            case .charge:
                ValueText(reading: reading, size: 32)
                Spacer(minLength: 0)
                row("Ajouté", "\(Reading.number(now.charge.energy, 1)) kWh")
                row("Durée", Reading.minutes(now.charge.duration))
                row("Départ", now.charge.startSoc.map { "\(Reading.number($0)) %" })
            case .arrival:
                ValueText(reading: reading, size: 30)
                Spacer(minLength: 0)
                row("Distance", state.distanceToArrival.map { "\(Reading.number($0)) km" })
                row("Batterie", state.energyAtArrival.map { "\(Reading.number($0)) %" })
                row("Trafic", state.trafficDelay.map { "\($0 >= 0.5 ? "+" : "")\(Reading.number($0)) min" })
            case .journey:
                ValueText(reading: reading, size: 32)
                Bar(fraction: now.journey.fraction ?? 0, tint: tint)
                Spacer(minLength: 0)
                row("Distance", state.distanceToArrival.map { "\(Reading.number($0)) km" })
                row("Batterie", state.energyAtArrival.map { "\(Reading.number($0)) %" })
            case .trend:
                ValueText(reading: reading, size: 30)
                Sparkline(values: now.trend.points(minutes: now.trendMinutes), tint: tint)
                Caption("\(now.trendMinutes) dernières min")
            case .realRange:
                ValueText(reading: reading, size: 32, level: level)
                Bar(fraction: reading.fraction ?? 0, tint: tint)
                Spacer(minLength: 0)
                row("Affichée", state.range.map { Reading.number($0) })
                row("Écart", now.realRange.flatMap { r in state.range.map { (r > $0 ? "+" : "") + Reading.number(r - $0) } })
                row("kWh/100", now.rangeConsumption.map { Reading.number($0, 1) })
            case .batteryPrep:
                ValueText(reading: reading, size: 32, level: level)
                Bar(fraction: reading.fraction ?? 0, tint: tint)
                Caption(prep)
                Spacer(minLength: 0)
                row("Fournit", state.maxDischarge.map { "\(Reading.number($0)) kW" })
                row("Récup.", state.regenMax.map { "\(Reading.number($0)) kW" })
            case .media: MediaView(media: state.media, large: true, progress: songFraction)
            case .cellBalance:
                ValueText(reading: reading, size: 30, level: level)
                Spacer(minLength: 0)
                row("Haute", state.cellVoltsMax.map { "\(Reading.number($0, 3)) V" })
                row("Basse", state.cellVoltsMin.map { "\(Reading.number($0, 3)) V" })
                row("Temp.", state.cellTempMin.flatMap { low in state.cellTemp.map { "\(Reading.number(low)) à \(Reading.number($0))°" } })
            case .regenTrip:
                ValueText(reading: reading, size: 30)
                Bar(fraction: (now.tripRegenShare ?? 0) / 100, tint: tint)
                Spacer(minLength: 0)
                row(now.config.regenInPercent ? "kWh" : "Part", now.config.regenInPercent ? Reading.number(trip.regen, 1) : now.tripRegenShare.map { "\(Reading.number($0)) %" })
                row("Consommé", "\(Reading.number(trip.energy + trip.regen, 1))")
                row("Net", "\(Reading.number(trip.energy, 1))")
            case .regenLifetime:
                ValueText(reading: reading, size: 30)
                Bar(fraction: (now.lifetimeRegenShare ?? 0) / 100, tint: tint)
                Spacer(minLength: 0)
                row(now.config.regenInPercent ? "kWh" : "Part", now.config.regenInPercent ? state.regenTotal.map { Reading.number($0) } : now.lifetimeRegenShare.map { "\(Reading.number($0)) %" })
                row("Fourni", state.dischargeTotal.map { Reading.number($0) })
            case .autopilot:
                Text(state.autopilotTitle ?? Reading.missing).font(.system(size: 24 * u, weight: .medium)).foregroundStyle(look.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                Caption("Distance \(state.followDistance.map(String.init) ?? Reading.missing)")
                FollowBars(distance: state.followDistance, tint: tint)
                Spacer(minLength: 0)
                Caption("Mains sur le volant")
                Text(state.handsOn?.title ?? Reading.missing).font(.system(size: 18 * u, weight: .medium))
                    .foregroundStyle(look.color(now.handsOnLevel) ?? look.text).lineLimit(1).minimumScaleFactor(0.7)
            case .brakes: BrakesView(now: now, tint: tint).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .torqueSplit: TorqueView(now: now, tint: tint, large: true).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .coolant:
                ValueText(reading: reading, size: 32, level: level)
                Bar(fraction: reading.fraction ?? 0, tint: tint)
                Spacer(minLength: 0)
                row("Visée", now.coolantTarget.map { "\(Reading.number($0))°" })
                row("Moteurs", now.coolantMotor.map { "\(Reading.number($0))°" })
                row("Cellules", state.cellTemp.map { "\(Reading.number($0))°" })
            case .phone:
                ValueText(reading: reading, size: 32, level: level)
                Bar(fraction: reading.fraction ?? 0, tint: tint)
                Spacer(minLength: 0)
                Caption(now.phone?.status ?? "Rien reçu")
            case .fastCharge:
                ValueText(reading: Complication.chargePower.reading(now), size: 30)
                Spacer(minLength: 0)
                row("Volts", now.chargerVolts.map { Reading.number($0) })
                row("Ampères", now.chargerAmps.map { Reading.number($0) })
                row("Batterie", state.packVolts.map { "\(Reading.number($0)) V" })
            case .altitude:
                ValueText(reading: reading, size: 30)
                if now.place?.altitude == nil { Caption(now.placeStatus) }
                Spacer(minLength: 0)
                row("Montée", "\(Reading.number(now.climb.up)) m")
                row("Descente", "\(Reading.number(now.climb.down)) m")
                row("Cap", now.compassText)
            case .compass:
                CompassDial(heading: now.place?.heading, tint: tint).frame(maxWidth: .infinity, maxHeight: .infinity)
                Group {
                    if let text = now.compassText {
                        Text(text).font(.system(size: 22 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                    } else { Caption(now.place == nil ? now.placeStatus : "En roulant") }
                }
                .frame(maxWidth: .infinity)
            case .climate:
                Text(onOff(state.climate.isOn)).font(.system(size: 28 * u, weight: .medium)).foregroundStyle(look.text)
                Spacer(minLength: 0)
                row("Dégivrage", state.climate.defrost.map { $0 ? "Oui" : "Non" })
                row("Avant", "\(seat(state.climate.frontLeft)) · \(seat(state.climate.frontRight))")
                row("Arrière", "\(seat(state.climate.rearLeft)) · \(seat(state.climate.rearCenter)) · \(seat(state.climate.rearRight))")
            case .gforce: GForceView(now: now, large: true).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .lamps:
                Text(state.lampSwitch?.title ?? Reading.missing).font(.system(size: 24 * u, weight: .medium)).foregroundStyle(look.text)
                Spacer(minLength: 0)
                LampList(lit: state.lamps, config: now.config)
            case .month:
                ValueText(reading: reading, size: 30)
                Spacer(minLength: 0)
                row("kWh/100", now.month.consumption.map { Reading.number($0, 1) })
                row("Coût", now.month.cost.map { "\(Reading.number($0, 0)) \(now.config.currency.rawValue)" })
                row("Rechargé", "\(Reading.number(now.month.charged))")
            case .chargeAdded:
                ValueText(reading: reading, size: 32)
                Spacer(minLength: 0)
                row("Durée", Reading.minutes(now.charge.duration))
                row("Départ", now.charge.startSoc.map { "\(Reading.number($0)) %" })
                row("Moy.", now.charge.duration > 0 ? "\(Reading.number(now.charge.energy / now.charge.duration * 3600)) kW" : nil)
            case .chargeCurve:
                ValueText(reading: reading, size: 30)
                Sparkline(values: now.charge.curve, tint: tint, fromZero: true)
                Caption(now.charge.curve.isEmpty ? "Pas de charge" : now.charge.duration < 60 ? "Début de charge" : "Depuis \(Reading.minutes(now.charge.duration))")
            case .peakPower, .peakSpeed, .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .peakPackVolts, .peakAuxVolts,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakPowerAvailable, .peakChargePower, .peakPer100, .peakCellSpread, .peakBrakes, .peakCoolant, .peakAltitude, .peakPhone:
                if let metric = item.peak {
                    ValueText(reading: reading, size: 30)
                    Spacer(minLength: 0)
                    row("Max", now.peaks[metric].map { Reading.number($0.high, metric.digits) })
                    if metric.hasLow { row(metric.lowTitle, now.peaks[metric].map { Reading.number($0.low, metric.digits) }) }
                    Caption("Touche : à zéro")
                }
            case .peaks:
                Spacer(minLength: 0)
                row("kW", extremes(.power))
                row("km/h", extremes(.speed))
                row("Mot. °C", extremes(.rearMotor))
                row("Cell. °C", extremes(.cells))
                row("Volts", extremes(.packVolts))
            case .nextTurn:
                TurnView(turn: now.turn, status: now.turnStatus, stacked: true).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .powerCurve:
                ValueText(reading: reading, size: 30)
                PowerCurve(values: history)
                if let high = now.powerMax { row("Max", "\(Reading.number(high)) kW") }
                Caption("20 secondes")
            default:
                CarOutline(state: state).frame(maxWidth: .infinity, maxHeight: .infinity)
                Caption(carSummary).frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var carSummary: String {
        guard state.knowsOpenings else { return Reading.missing }
        if state.openings == [.frunk, .trunk] { return "2 coffres ouverts" }
        if let first = state.openings.first { return state.openings.count == 1 ? first.short : "\(state.openings.count) ouverts" }
        // Mieux vaut le dire que d'annoncer que tout est fermé.
        if !state.knowsTrunks { return "Coffres : rien reçu" }
        return state.locked == true ? "Verrouillée" : "Tout est fermé"
    }

    private func row(_ label: String, _ value: String?) -> some View {
        HStack {
            Caption(label)
            Spacer(minLength: 2)
            Text(value ?? Reading.missing).font(.system(size: 18 * u, weight: .medium)).monospacedDigit()
                .foregroundStyle(look.text).lineLimit(1).fixedSize()
        }
    }
}

struct Bar: View {
    @Environment(\.look) private var look
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(look.line)
            Capsule().fill(tint).frame(width: max(geo.size.height, geo.size.width * fraction))
        }
        .frame(height: 5 * look.u)
    }
}

/// Consommation au-dessus de la ligne, récupération en dessous.
struct PowerCurve: View {
    @Environment(\.look) private var look
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            let top = max(60, values.max() ?? 0), bottom = max(30, -(values.min() ?? 0))
            let zero = size.height * top / (top + bottom)
            var axis = Path()
            axis.move(to: CGPoint(x: 0, y: zero)); axis.addLine(to: CGPoint(x: size.width, y: zero))
            context.stroke(axis, with: .color(look.line), lineWidth: 1)
            guard values.count > 1 else { return }
            let step = size.width / CGFloat(DashModel.historyCount - 1)
            let offset = CGFloat(DashModel.historyCount - values.count) * step
            var line = Path()
            for (i, v) in values.enumerated() {
                let point = CGPoint(x: offset + CGFloat(i) * step, y: zero - v / (top + bottom) * size.height)
                if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            context.stroke(line, with: .color(look.color(.power)),
                           style: StrokeStyle(lineWidth: 2.5 * look.u, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Courbe simple, sur toute la largeur.
struct Sparkline: View {
    @Environment(\.look) private var look
    let values: [Double]
    let tint: Color
    /// Garde le zéro en bas, pour comparer des hauteurs. Sinon l'échelle suit les valeurs.
    var fromZero = false

    var body: some View {
        Canvas { context, size in
            guard values.count > 1, let high = values.max(), let low = values.min() else {
                var base = Path()
                base.move(to: CGPoint(x: 0, y: size.height / 2)); base.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(base, with: .color(look.line), lineWidth: 2 * look.u)
                return
            }
            let bottom = fromZero ? 0 : low
            // Une variation de moins de 5 unités ne doit pas remplir toute la hauteur.
            let span = max(5, high - bottom), inset = 3 * look.u
            var line = Path()
            for (i, v) in values.enumerated() {
                let fx = CGFloat(i) / CGFloat(values.count - 1), fy = CGFloat((v - bottom) / span)
                let point = CGPoint(x: inset + (size.width - 2 * inset) * fx,
                                    y: size.height - inset - (size.height - 2 * inset) * fy)
                if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            context.stroke(line, with: .color(tint),
                           style: StrokeStyle(lineWidth: 3 * look.u, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Voiture vue de dessus, avec les ouvrants ouverts en couleur d'alerte.
struct CarOutline: View {
    @Environment(\.look) private var look
    let state: CarState

    var body: some View {
        Canvas { context, size in
            let h = size.height, w = h * 0.46, x = (size.width - w) / 2
            let line = 2.2 * look.u
            func at(_ px: CGFloat, _ py: CGFloat) -> CGPoint { CGPoint(x: x + px * w, y: py * h) }
            let body = Path(roundedRect: CGRect(x: x, y: line, width: w, height: h - 2 * line), cornerRadius: w * 0.36)
            // Un coffre ouvert colore tout son bout de la voiture : un trait ne se voyait pas.
            for (opening, top, bottom) in [(Opening.frunk, 0.0, 0.24), (.trunk, 0.82, 1.0)] where state.openings.contains(opening) {
                var part = context
                part.clip(to: body)
                part.fill(Path(CGRect(x: x, y: top * h, width: w, height: (bottom - top) * h)), with: .color(look.warning))
            }
            context.stroke(body, with: .color(look.muted), lineWidth: line)
            for (y, bend) in [(0.32, -0.07), (0.78, 0.06)] {
                var glass = Path()
                glass.move(to: at(0.14, y)); glass.addQuadCurve(to: at(0.86, y), control: at(0.5, y + bend * 2))
                context.stroke(glass, with: .color(look.muted), lineWidth: line)
            }
            let segments: [(Opening, CGPoint, CGPoint)] = [
                (.frontLeft, at(0, 0.34), at(-0.45, 0.46)), (.frontRight, at(1, 0.34), at(1.45, 0.46)),
                (.rearLeft, at(0, 0.55), at(-0.45, 0.67)), (.rearRight, at(1, 0.55), at(1.45, 0.67)),
            ]
            for (opening, a, b) in segments where state.openings.contains(opening) {
                var path = Path()
                path.move(to: a); path.addLine(to: b)
                context.stroke(path, with: .color(look.warning), style: StrokeStyle(lineWidth: 5 * look.u, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
