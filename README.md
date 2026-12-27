# Contrail

A SwiftUI flight tracker for iOS 17+. Add a flight by its number and follow it on a live map: gates, delays, takeoff and landing times, the aircraft, and where it is right now. Completed flights add up to lifetime stats in **Logbook**.

This started as a fork of [chrisfree/flightySwiftUI](https://github.com/chrisfree/flightySwiftUI), a UI playground. Contrail is a working app with its own name and design.

## Features

- **My Flights**: upcoming and past flights on a full-screen map with great-circle routes and a live plane marker
- **Add a flight**: search by flight number and local departure date, then pick the leg
- **Flight detail**: status banner, scheduled vs. revised times with the delay, terminal/gate/baggage belt, times in airport-local zones, in-flight progress (altitude, speed, heading), aircraft type and registration
- **Seat & booking**: seat, cabin, confirmation code, notes
- **Logbook**: distance, hours aloft, airports, countries, airlines, on-time rate, average delay, records, top routes and aircraft, filtered by year
- **Auto-refresh**: spends the API quota carefully (every 10 min around the flight, hourly within 24 h, otherwise twice a day)
- Sharing, pull to refresh, swipe to delete, miles/km setting

## Design system

Every color, type style, spacing step and radius lives in `Contrail/DesignSystem/Tokens.swift` (light and dark). Screens are built from the components in `Components.swift`. To see every token and component in one place, open **Settings → Design system** in the app.

## Flight data

Go to **Settings → Flight data** and pick a source:

| Source | Notes |
| --- | --- |
| **Simulated** (default) | Works offline. It makes up a realistic, deterministic flight for any number, and the flight moves with the clock. Good for development. |
| **AeroDataBox** | Live data via [RapidAPI](https://rapidapi.com/aedbx-aedbx/api/aerodatabox). Paste your key in Settings; it's stored in the Keychain. |

Providers implement `FlightDataProvider`, so adding another source (FlightAware AeroAPI, etc.) only takes a new type.

## Development

Open `Contrail.xcodeproj` and run the `Contrail` scheme. The project uses folder-synced groups, so new files in `Contrail/` or `ContrailTests/` are picked up automatically.

Debug launch arguments:

- `-seedDemo` adds three live simulated flights and twelve past flights to an empty store
- `-openFirst` opens the first upcoming flight

```
Contrail/
  App/         entry point, shared UI state
  Models/      FlightSnapshot (provider-neutral), TrackedFlight (SwiftData), FlightStats
  Services/    providers (AeroDataBox, simulator), refresh policy, Keychain
  DesignSystem/ tokens (color, type, spacing, radius), components, catalog
  Views/       map, list, add, detail, logbook, settings
  Utilities/   geo math, formatting/theme, preview data
ContrailTests/ decoding, geo, stats, matching
```

## Roadmap

- [ ] Local notifications for gate changes, delays, boarding, landing
- [ ] Live Activity / Dynamic Island and widgets
- [ ] Background refresh (BGAppRefreshTask)
- [ ] Inbound aircraft ("where's my plane") and connection risk
- [ ] Import from calendar / email confirmations
- [ ] iCloud sync
