<p align="center">
  <img src="screenshots/icon.png" width="110" alt="Pitchside Icon"/>
</p>

<h1 align="center">Pitchside for AsteroidOS</h1>

<p align="center">
  Live football scores, fixtures, league standings, and full Match Center for <strong>AsteroidOS 2.x</strong> smartwatches — works over Watch Wi-Fi or automatically via the <a href="https://github.com/KeyDouCom/AsteroidSyncPlus">AsteroidSync+</a> BLE Bridge, with zero API keys required.
</p>

<p align="center">
  <img src="screenshots/games.png" width="210" alt="Matchday Fixtures & Live Scores"/>
  &nbsp;&nbsp;
  <img src="screenshots/match-stats.png" width="210" alt="Match Center Stats"/>
  &nbsp;&nbsp;
  <img src="screenshots/tables.png" width="210" alt="League Standings"/>
</p>

---

## Features
- **9 Competitions:** Premier League, UEFA Champions League, EFL Championship, FA Cup, La Liga, Bundesliga, Serie A, Ligue 1, and Scottish Premiership.
- **Matchday View:** Browse live scores, upcoming fixtures, and past results across any day (`‹ ›`), with a live match counter badge.
- **Full Match Center:** Tap any match to inspect **Key Events** (goals, yellow/red cards, substitutions), **Match Stats** (possession, shots, on target, corners, fouls, saves), and **Starting XI** lineups.
- **League Standings:** Full competition tables with Played, Goal Difference, Points, and zone colour bars.
- **Wi-Fi + BLE Bridge Ready:** Uses direct Watch Wi-Fi when connected, and seamlessly falls back to the **AsteroidSync+ BLE HTTP Proxy** (`127.0.0.1:8765`) when Wi-Fi is off.

---

## Install

### Option 1 — AsteroidSync+ Watch Store *(Recommended)*
Open **AsteroidSync+ → Watch Store → Apps → Daily → Pitchside** and tap **Install** (works over USB cable or Wi-Fi).

### Option 2 — Manual Install (ARMv7 AsteroidOS 2.x)
Download `asteroid-pitchside-armv7.tar.gz` from [Releases](https://github.com/KeyDouCom/asteroid-pitchside/releases) and extract onto your watch:
```bash
tar -xzf asteroid-pitchside-armv7.tar.gz
cp asteroid-football /usr/bin/asteroid-football
chmod 755 /usr/bin/asteroid-football
cp asteroid-football.desktop /usr/share/applications/asteroid-football.desktop
```

---

## Building from Source
Requires the **AsteroidOS 2.x cross-compilation SDK** (`qml-asteroid` + `libcurl`):
```bash
source /path/to/asteroidos-sdk/environment-setup-armv7vehf-neon-oe-linux-gnueabi
mkdir build && cd build
cmake .. && make -j$(nproc)
```

---

## Credits
- Uses API provided by [rezarahiminia/livescoreFootball](https://github.com/rezarahiminia/livescoreFootball).

---

## License
Released under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE).
