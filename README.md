<div align="center">

# ✈️ Contrail

**A native SwiftUI flight tracker for iPhone.**
Follow your flights live on a 3D globe, get gate and delay alerts, and keep a holographic passport of everywhere you've flown.

![iOS 17.2+](https://img.shields.io/badge/iOS-17.2%2B-000?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![SwiftData](https://img.shields.io/badge/Storage-SwiftData-34C759)
![Live Activities](https://img.shields.io/badge/Live%20Activities-Dynamic%20Island-AF52DE)

<img src="docs/images/hero.jpg" alt="Contrail: My Flights, Passport and Delay Report" width="900">

</div>

---

## Highlights

<table>
<tr>
<td align="center" width="25%"><img src="docs/images/list.jpg" width="200"><br><b>My Flights</b><br><sub>Live globe, great-circle routes and a plane that points where the real one does</sub></td>
<td align="center" width="25%"><img src="docs/images/detail.jpg" width="200"><br><b>Flight page</b><br><sub>Gates, terminals, belts, delays, "Arrived 13m Early · Total 35m"</sub></td>
<td align="center" width="25%"><img src="docs/images/passport.jpg" width="200"><br><b>Passport</b><br><sub>Every flight you've taken, filtered by year</sub></td>
<td align="center" width="25%"><img src="docs/images/ppage.jpg" width="200"><br><b>Contrail Passport</b><br><sub>Holographic foil that follows the tilt of your phone</sub></td>
</tr>
<tr>
<td align="center"><img src="docs/images/delays.jpg" width="200"><br><b>Delay Report</b><br><sub>Minutes lost, worst delay, worst airline, airport and airline performance</sub></td>
<td align="center"><img src="docs/images/aircraft.jpg" width="200"><br><b>Aircraft Stats</b><br><sub>Every type you've flown, drawn to scale</sub></td>
<td align="center"><img src="docs/images/search.jpg" width="200"><br><b>Search</b><br><sub>Airlines, airports, routes and flight numbers</sub></td>
<td align="center" valign="middle"><sub>Screenshots use the built-in<br><b>simulated</b> flights,<br>not real bookings.</sub></td>
</tr>
</table>

## Features

**Tracking**
- Add a flight by number and date, by route, or **manually** (also for past flights, up to 10 years back)
- Live position from [adsb.lol](https://adsb.lol) while airborne, with the real heading
- Departure and arrival: scheduled vs. actual times, gate, terminal, baggage belt, local time zones
- Arrival summary: *Arrived 1h 44m Late · Total 14h 47m • 10.557 km*
- Where's my plane: the inbound leg and its delay
- Weather layers on the map (radar and clouds), airport boards, conditions and stats
- Leave-for-the-airport planner, calendar import

**Alerts & system**
- Local alerts for gate and terminal changes, delays, boarding and landing
- Live Activity on the Lock Screen and in the Dynamic Island
- Background refresh that spends the API quota carefully

**Passport**
- Lifetime and yearly stats: flights, distance, hours, airports, airlines and countries
- **Delay Report** and **Aircraft Stats**, with sharing
- *Not Boarded* status: the flight stays in your history but is left out of the stats
- Delays come only from real times, never from the schedule alone

**Your data**
- Import and export **CSV** in the detailed Contrail layout or the **myFlightradar24** layout
- Seat, cabin, seat type, reason and booking code per flight
- Everything stays on the device (SwiftData); API keys live in the Keychain

## Flight data

Go to **Settings → Flight data** and pick a source:

| Source | Used for | Notes |
|---|---|---|
| **Simulated** (default) | Everything | Works offline. It makes up a realistic, deterministic flight for any number, and the flight moves with the clock. |
| **[AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox)** | Before and after the flight | Schedules, gates, belts and aircraft. Paste your RapidAPI key in Settings; it's stored in the Keychain. |
| **[adsb.lol](https://adsb.lol)** | In the air | Free, no key. Position and heading. Data © adsb.lol contributors, [ODbL](https://opendatacommons.org/licenses/odbl/). |

Providers implement `FlightDataProvider`, so a new source (e.g. FlightAware AeroAPI) only takes a new type.

## Getting started

```bash
git clone git@github.com:marcoulakis/ContrailSwiftUI.git
cd ContrailSwiftUI
open Contrail.xcodeproj
```

1. Pick the `Contrail` scheme and an iPhone simulator (iOS 17.2+).
2. To run on a device, set your own **Team** and **bundle identifier** in *Signing & Capabilities* for the app and the widget extension.
3. Run. The app starts with simulated data; add an AeroDataBox key in Settings for real flights.

<details>
<summary><b>Debug launch arguments</b></summary>

| Argument | Does |
|---|---|
| `-seedDemo` | Adds three live simulated flights to an empty store |
| `-seedHistory` | Adds simulated past flights for the Passport |
| `-openFirst` | Opens the first upcoming flight |
| `-openFlight <number>` | Opens a flight by number |
| `-openSearch` | Opens Search |
| `-lookup <number>` | Searches a flight number |
| `-passport` | Opens the Passport tab |
| `-openReport passport\|delays\|aircraft` | Opens a Passport report |
| `-scrollTo <id>` | Scrolls a report to a section |
| `-large` | Raises the sheet to full height |
| `-importCSV <path>` | Imports a CSV at launch (simulator) |

</details>

## Project layout

```
Contrail/
  App/         entry point, shared state
  Models/      FlightSnapshot (provider-neutral), TrackedFlight (SwiftData), stats
  Services/    providers, live tracker, refresh, alerts, Live Activities, CSV, liveries, Keychain
  Style/       colors, badges, flags, holographic foil
  Views/       map, My Flights, flight page, Passport, airport, search, settings
  Resources/   country flags, world map
ContrailWidgets/  Live Activity
Shared/           code and assets shared by the app and the widgets
ContrailTests/    decoding, geo math, stats, CSV, matching
```

## Roadmap

The full plan, including languages and the AWS backend for push alerts and Live Activities with the app closed, is in **[docs/ROADMAP.md](docs/ROADMAP.md)** (Portuguese).

Next up:
- [ ] Multiple languages (String Catalogs)
- [ ] AWS backend: flight-data proxy, flight watcher, APNs alerts and Live Activity push
- [ ] Real airline liveries
- [ ] Boarding pass scanning
- [ ] Friends

## Credits

- Started as a fork of [chrisfree/flightySwiftUI](https://github.com/chrisfree/flightySwiftUI), a UI playground. Contrail is a separate app with its own name, code and design.
- Country flags: [circle-flags](https://github.com/HatScripts/circle-flags) (MIT), see `Contrail/Resources/Flags/LICENSE-circle-flags.txt`.
- Live positions: [adsb.lol](https://adsb.lol), ODbL.
- Airline logos are trademarks of their airlines and are used only to identify them. Sources are listed in [`AirlineLogos/README.md`](AirlineLogos/README.md).
