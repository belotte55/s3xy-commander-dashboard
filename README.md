<div align="center">

# S3XY Commander Dashboard

**A clean, fully customizable iPhone dashboard for your Tesla.**<br>
It reads live data from an Enhauto S3XY Commander over Bluetooth, and never sends a command to the car.

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-000?logo=apple)
![Swift 5](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![Read-only](https://img.shields.io/badge/car%20access-read--only-2EA043)

<img src="docs/classic.png" width="820" alt="Classic view at night: speed in the center, power ring, brake temperatures, torque split and real range">

</div>

> [!NOTE]
> Unofficial hobby project, not affiliated with Tesla or Enhauto. The interface is in French.

## Highlights

- **Seven view styles**: Classic, Bento, Halo, Ribbon, Poster, Duo and City, each with its own options.
- **Driver-assist animation**: a glowing outline, a road and lane lines over any view while cruise control or Autopilot is active, plus speed digits in color, neon, liquid or shine, with flames, sparks, waves, a speed trail and more. Mix them freely and set color, strength, width and speed.
- **Themes**: original little characters that pop out from behind the tiles at random, plus matching effects. Four themes, with size, frequency and a calmer mode while driving. A fifth theme uses your own transparent PNGs, picked from Photos or Files and kept on the iPhone.
- **Live weather effects** (off by default): rain, snow, fog, storms, sun or stars over any view. The app sends a location rounded to about 10 km to [Open-Meteo](https://open-meteo.com/), at most every 15 minutes.
- **Hands-on-wheel alert**: six animations, from pulsing edges to a full-screen steering wheel, chosen separately for the first request and the urgent one.
- **Complications, like on an Apple Watch**: pick what goes where, in round, wide, large or text form. The picker has a search field, and the Classic view has a slot in each top corner. Besides car data, you can show the iPhone's own battery. Twenty values also keep their minimum and maximum until you tap to reset them.
- **Navigation in the center**: next turn, distance and street, with the speed and the limit right below.
- **As many views as you like**: swipe between them, or swipe up to reorder, duplicate, disable or delete them.
- **Automatic screens** for parking and charging.
- **Day and night looks**, in black and white, a single color, or one color per type of data.
- **Built-in simulation**: explore the whole app without a car.

## Gallery

| | |
|:---:|:---:|
| <img src="docs/halo.png" alt="Halo style"><br>**Halo**: the power gauge runs along the screen edge | <img src="docs/bento.png" alt="Bento style"><br>**Bento**: colorful cards |
| <img src="docs/ribbon.png" alt="Ribbon style"><br>**Ribbon**: a scrolling speed scale | <img src="docs/duo.png" alt="Duo style"><br>**Duo**: a bold two-tone split |
| <img src="docs/poster.png" alt="Poster style"><br>**Poster**: huge speed, simple list | <img src="docs/travel.png" alt="Classic style by day"><br>**Classic** by day, with altitude and compass |

<div align="center">
<img src="docs/city.png" width="620" alt="City style"><br>
<b>City</b>: next turns, route shape, current street and arrival, for places you do not know

<img src="docs/overview.png" width="620" alt="Overview of all views"><br>
<b>Swipe up</b> to manage all your views
</div>

<sub>All screenshots use simulated data.</sub>

## What it can show

| Area | Data |
|---|---|
| **Driving** | Speed, gear, turn signals, speed limit with over-speed colors, blind spot, pedal, power, torque split, g-force, tilt |
| **Battery** | Charge, displayed and real-world range, cell temperature and balance, voltage, coolant, available and regen power |
| **Energy** | Live, recent and trip consumption, recovered energy, cost, trip and charge history with CSV export |
| **Charging** | Power, curve, energy added, time left, end time, charger volts and amps |
| **Navigation** | Arrival, remaining distance, battery on arrival, optional turn arrows, distance to the next turn, following turns and route shape computed with Apple Maps |
| **Car** | Doors and trunks, lights, wipers, climate, seat heating, music, motor and brake temperatures, Autopilot state |
| **iPhone** | Altitude, elevation gain, compass |

You can also set your own alerts (color, banner, sound, vibration) and keep min/max records.

## Read-only by design

The code that can trigger actions was **removed** from the bundled Bluetooth library. The app only sends what it needs to connect, identify the phone and subscribe to data.

- No account, no analytics, no server.
- Turn arrows are off by default. If you enable them, your position and destination are sent to Apple Maps.
- Weather effects are off by default. If you enable them, a location rounded to about 10 km is sent to Open-Meteo.
- Altitude and compass readings stay on the iPhone.

## Project status

The app is young. Please read this before relying on it:

| | |
|---|---|
| ✅ | The Bluetooth connection and data stream were checked in a real car, using a small Mac test app built on the same library |
| ✅ | The iPhone app is covered by unit tests and replayable UI tests in the iOS 26.5 simulator |
| ⚠️ | The iPhone app itself has **not yet been tested in a car** |
| ⚠️ | Some values have an unconfirmed scale or meaning: brake and coolant temperatures, torque, charger volts and amps, Autopilot state, speed limit, blind spot. Several scales can be adjusted in Settings |

> [!WARNING]
> This is not a safety device. Always trust the car's own screen, your mirrors and the road. Set the app up while parked.

## Getting started

**You need** a Mac with Xcode 26, an iPhone on iOS 17 or later, and an Enhauto S3XY Commander (not needed for the simulation).

1. Clone the repository:
   ```bash
   git clone https://github.com/belotte55/s3xy-commander-dashboard.git
   ```
2. Open `TableauDeBord.xcodeproj` in Xcode.
3. To run on an iPhone, choose your team under **Signing & Capabilities** and change the bundle identifier.
4. Run the app, then tap **Essayer la simulation** (try the simulation) or **Connecter ma voiture** (connect my car).

For sideloading, `./creer-ipa.sh` builds an unsigned `.ipa`.

**Useful gestures:** long press to customize, swipe sideways to change views, swipe up to see them all, tap the speed to focus on it.

## Under the hood

| Folder | Role |
|---|---|
| `App/` | SwiftUI interface, Bluetooth session, location and motion |
| `Moteur/Sources/DashCore/` | Data model, layouts, trips, alerts, history, simulation |
| `Moteur/Sources/S3XYCommander/` | Bluetooth protocol and decoding ([what changed](Moteur/Sources/S3XYCommander/MODIFICATIONS.md)) |
| `.argent/e2e/` | UI tests for [Argent](https://github.com/software-mansion/argent) |

Run the unit tests with:

```bash
cd Moteur && swift test
```

## License

Released under the [MIT license](LICENSE). The bundled S3XYCommander library keeps its own copyright notice.

## Credits

The Bluetooth work builds on [S3XYCommander](https://github.com/niklaswa/S3XYCommander) by Niklas, under the [MIT license](Moteur/Sources/S3XYCommander/LICENSE). Tesla, S3XY and Enhauto are trademarks of their respective owners.
