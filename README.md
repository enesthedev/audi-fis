<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/mark-dark.svg">
    <img src=".github/assets/mark-light.svg" alt="Audi FIS logo" width="120">
  </picture>
</p>

<h1 align="center">Audi FIS</h1>

<p align="center">
  An engine information display, alarm logic and toolkit for a Nextion screen in the Minikss B5 project car.
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#hardware">Hardware</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#everyday-work">Everyday work</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#license">License</a>
</p>

<p align="center">
  <img src="docs/screenshots/all-pages.png" alt="Every page of the display: five data pages and seven warnings">
</p>

The car runs an ECUMaster EMU Black. An ESP32 reads the ECU over CAN and streams values to a 3.5" Nextion touch screen. This repository holds everything on the screen side: the page code pasted into Nextion Editor, a simulator that runs that code on a PC, the renderer that draws every page, and tools that read and patch the `.HMI` project file directly. The ESP32 firmware is not part of it.

## Features

- **Data pages.** Overview, Boost, Lambda, Oil Temp and Ignition, each with one large value, a bar with a target notch and three supporting values. A touch on the arrow moves to the next page.
- **Warnings.** Oil pressure low, oil temperature high, coolant temperature high, knock, brake check, check engine and engine cold. Each one takes over the screen in red and steps aside by priority when a more urgent one starts.
- **Oil pressure limit.** The minimum pressure follows rpm and oil temperature instead of one fixed number, so 2.6 bar at 3000 rpm and 85 °C warns, while the same pressure on hot oil does not.
- **Knock.** Knock events above 2000 rpm feed a leaky counter. Single events fade away; only sustained knock raises the warning.
- **Engine cold.** Below 70 °C coolant the screen starts on ENGINE COLD and stays there. Once the engine has been warm it never comes back until power is cut.
- **Lambda states.** The lambda box shows WAIT after key-on, ERR for a sensor fault, `-.--` on fuel cut, and LEAN or RICH, with a debounce so it does not flicker.
- **No dark flashes.** Pages change by dimming to 40 % and back in a quarter of a second, and values are restored before the new page is drawn, so a 0 never shows.
- **Splash.** Four sponsor logos fade in and out at boot. Cropped frames brought the compiled file from 27.6 MB down to 8.1 MB.

## Screenshots

| | | | |
| --- | --- | --- | --- |
| ![Overview](docs/screenshots/overview.png) | ![Boost](docs/screenshots/boost.png) | ![Lambda](docs/screenshots/lambda.png) | ![Oil temperature](docs/screenshots/oiltemp.png) |
| ![Ignition timing](docs/screenshots/ign.png) | ![Engine cold](docs/screenshots/cold.png) | ![Oil pressure low](docs/screenshots/oilwarn.png) | ![Knock detected](docs/screenshots/knock.png) |

Overview, Boost, Lambda and Oil Temp; then Ignition, the engine-cold page and two warnings. Every frame is rendered by `design/renderer` at the screen's own size, with the live values drawn in the display's fonts.

## Hardware

| Part    | What it is                                                                 |
| ------- | -------------------------------------------------------------------------- |
| Screen  | Nextion NX4832K035, 3.5" Enhanced series, used in portrait                 |
| ECU     | ECUMaster EMU Black, sending its data on CAN                               |
| Bridge  | ESP32 that reads the CAN stream and writes values to the screen on serial  |
| Upload  | Any USB-serial adapter on the screen's RX/TX                               |

## Getting started

You need Windows with PowerShell 5 for the scripts (they use `System.Drawing`), Nextion Editor 1.68.2 for the project, and Python 3 for uploads from macOS or Linux. No fonts ship here: bring your own `.zi` fonts and regenerate `design/renderer/zi.js` from them.

```powershell
powershell -ExecutionPolicy Bypass -File nextion\sim.ps1   # run every test scenario against the page code
```

Then open your project in Nextion Editor and paste each file into its event, as `nextion/README.md` lists page by page (Turkish). Every `.txt` file there is the full text of one event.

```bash
python3 tools/nextion_upload.py MinikssB5.tft    # upload over USB-serial, finds /dev/cu.usbserial* itself
```

## Everyday work

```powershell
powershell -ExecutionPolicy Bypass -File nextion\sim.ps1                    # simulate after any code change
powershell -ExecutionPolicy Bypass -File nextion\kaynak\build.ps1           # rebuild per-page tm_warn from the shared core
powershell -ExecutionPolicy Bypass -File design\renderer\render-oem.ps1     # redraw every page, background and spec.json
powershell -File tools\extract.ps1 -Hmi MinikssB5.HMI -OutDir pics          # pull every picture out of the project
powershell -File tools\patch_i.ps1 -Hmi MinikssB5.HMI -Id 92 -Png pic.png   # replace one picture in place
```

Some design scripts still resolve their paths against the original work folder; check `$work` at the top of a script before running it.

## How it works

- **Page code.** Each page has a `tm_warn` timer (100 ms) that runs the alarm engine: it reads the values the ESP32 wrote into hidden components, decides the most urgent alarm, holds it for at least 3 s and switches pages. One shared core (`nextion/kaynak/tm_warn_core.txt`) is built into a file per page by `build.ps1`.
- **Hidden inputs.** Values that a page does not show still land on it in components drawn black on black, so every page can run the full alarm check.
- **Always page 1.** The ESP32 sends values according to the page the screen reports. The screen therefore always answers `66 01 FF FF FF` ("page 1"), once per page load and about once a second, and receives every value.
- **Simulator.** `nextion/sim.ps1` reads the event files as they are and interprets Nextion's script: integer arithmetic, left to right, no operator precedence, code after `page` dropped, components reset on page change. Its scenarios cover oil pressure, knock, warm-up, alarm hold, lambda states and the boot splash.
- **HMI file.** `tools/HmiLib.cs` reads the `.HMI` file table and the picture resources. `patch_i.ps1` writes a PNG as RGB565 straight into one picture without changing the file length, so Nextion Editor still opens the project.
- **Fonts.** `design/src/ZiFont.cs` decodes Nextion's `.zi` font format (version 6), so the renderer draws values with the same glyphs as the screen.
- **Upload.** `tools/nextion_upload.py` implements Nextion's upload protocol 1.2 in plain Python: when the screen already holds part of the file, it skips ahead and sends only the rest.
- **Colour.** One red, `#E0001B` (RGB565 `0xE003`), at a few ink levels on black. `design/DESIGN.md` lists the tokens and the layout grid.

## License

- [LICENSE](LICENSE): the author's own code, scripts and documentation are under the MIT License.
- Fonts are not included. Audi Type and Arial Narrow are licensed by their owners and may not be redistributed; the compiled `.HMI` and `.tft` files embed them, so those stay out of the repository too.
- The splash logos in `design/splash` belong to Audi Sport, ECU Laz, GTECH and Hipopotam and are here only to show the boot sequence.

This is an unofficial hobby project, not affiliated with or endorsed by AUDI AG, ECUMaster or Nextion; "Audi" and "Audi Sport" are trademarks of AUDI AG. It shows engine warnings in a car, is not road-certified and comes with no warranty: test every warning before you rely on it.
