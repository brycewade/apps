# TAR1090 Flights

Shows the nearest aircraft seen by **your own tar1090 receiver** as a flight card: airline logo, flight number, airline, aircraft type, origin and destination airports, and how far along its route it is. Renders at 64×32 and 128×64 (2x).

- **Aircraft type** comes from your tar1090's `aircraft.json` (readsb with its aircraft database), shortened to the model, e.g. `BOEING 757-200` → `757-200`.
- **Route**, in order:
  1. With a FlightAware AeroAPI key: the flight FlightAware has in the air under the nearest aircraft's callsign, if that's an airline callsign within the AeroAPI range. Progress is the share of the flight time from takeoff to the estimated landing.
  2. Otherwise [adsb.lol](https://api.adsb.lol/docs) and [adsbdb](https://www.adsbdb.com), which list routes by callsign. Every leg from both (adsb.lol lists each stop of a multi-stop flight number) is checked against the aircraft, and the best fit is shown. Progress is the share of the distance flown.
- **Callsign routes are often out of date**, so a leg doesn't fit when going via the aircraft would be more than 1.5× the direct distance, or when the aircraft is flying away from the destination more than 50 km from either airport. With no leg that fits, the route is unknown.
- **Airline** comes from adsbdb by callsign.
- **Where to look**: the compass point from the receiver and the angle above the horizon (e.g. `NE 33°`), from tar1090's bearing and distance and the aircraft's barometric altitude, allowing for the Earth's curvature. At 64×32 only the compass point is shown.
- Without a known route, the card shows altitude, ground speed and distance instead.
- When no airborne aircraft with a callsign and a recent position is in range, the app skips its turn.

## Configuration

| Field | Default | Notes |
|-------|---------|-------|
| **tar1090 URL** | blank | Base URL of your tar1090, e.g. `http://192.168.1.20:8080`. Blank shows sample data. |
| **Aircraft to show** | Nearest with a known route | Or **Nearest aircraft**. The first checks routes for up to the 8 nearest aircraft and falls back to the nearest. |
| **Receiver elevation (ft)** | `0` | Ground elevation at the receiver, for the angle above the horizon. |
| **FlightAware AeroAPI key** | blank | Optional [AeroAPI](https://flightaware.com/aeroapi) key. FlightAware bills each lookup (personal tier: a monthly allowance is free); answers are cached for an hour. |
| **AeroAPI range (mi)** | `5` | AeroAPI is asked only about aircraft within this distance, to limit lookups. |
| **Logostream API key** | blank | Optional [logostream.dev](https://airline.logostream.dev) key for logos of airlines without one here. |

Distance is tar1090's distance from the receiver, so tar1090 needs the receiver location set.

## Logos

Logos are looked up by ICAO airline code (the first three letters of the callsign), in this order:

1. `CUSTOM` near the top of `tar1090_flights.star`: your own logos. They also replace built-in ones.
2. `BUILT_IN`: the tail logos from the Flights Nearby app.
3. logostream.dev, if a key is set.
4. A colored badge with the airline's code.

To add your own logo, put a PNG of up to 30×30 pixels in `images/custom/`, load it in `tar1090_flights.star` and add it to `CUSTOM`, e.g. `"SWA": SWA_CUSTOM_LOGO.readall()`.

## Credits

- Inspired by [FlightWall](https://theflightwall.com)'s flight displays.
- [Flights Nearby](../flightsnearby) by eddichen: the flight card idea (tail logo, flight number, route, aircraft type) and the built-in tail logos.
- [Flights Nearby (ADS-B)](../flightsnearby_adsb) by vtsao: the ICAO codes for the built-in logos and the optional [Logostream](https://airline.logostream.dev/) logo lookup.
- [TAR1090 ADS-B](../tar1090adsb) by Cameron Battagler: reading aircraft from your own tar1090 and picking the nearest by tar1090's distance.
- [adsbdb](https://github.com/mrjackwills/adsbdb) by Jack Wills: routes and airlines.
- [adsb.lol](https://www.adsb.lol): routes (ODbL 1.0).
- [FlightAware AeroAPI](https://flightaware.com/aeroapi): routes, with your own key.
- [readsb](https://github.com/wiedehopf/readsb) and [tar1090](https://github.com/wiedehopf/tar1090) by wiedehopf: aircraft positions and the aircraft type database.

## Data source & terms

adsbdb's flight route data is the work of David Taylor, Edinburgh and Jim Mason, Glasgow, and may not be copied, published, or incorporated into other databases without the explicit permission of David J Taylor, Edinburgh. This app only looks routes up for display and caches them briefly.
