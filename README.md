<p align="center"><img src="docs/icon.png" width="112" alt=""></p>
<h1 align="center">Pulse</h1>
<p align="center">A live hardware monitor for macOS, in a window and in the menu bar.</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pulse-dark.png">
  <img src="docs/pulse-light.png" alt="The Pulse window with panels for CPU, GPU, memory, disk and network">
</picture>

The same readings at a glance in the menu bar, even with the window closed:

<img src="docs/menu-bar.png" width="643" alt="The macOS menu bar showing CPU 3.98 GHz, GPU TEMP 75°C, GPU 0% and RAM 33%">

Click it for a quick look at everything:

<img src="docs/quick-panel.png" width="528" alt="The quick panel under the menu bar, with CPU, GPU, memory, disk and network readings and buttons to open or quit Pulse">

## What it shows

| Panel | Readings |
|---|---|
| **CPU** | Actual clock in GHz, usage, package power, and the clock and load of every thread |
| **GPU** | Usage, temperature, video memory in use, and the core clock if the driver reports it |
| **Memory** | Memory used, usage, pressure and swap |
| **Disk** | Read and write speed in MB/s, free space |
| **Network** | Download and upload speed in MB/s, link speed |

- Updates every 0.25, 0.5, 1 or 2 seconds. Press Space to pause the window.
- Each chart covers the last 60 seconds. Point at a chart or a core for exact values.
- The menu bar shows CPU clock, temperature, GPU and memory, and stays live when the window is closed.
- Built with SwiftUI and Liquid Glass, in light and dark mode. No dependencies, and no root access or extra
  drivers needed for the readings.

## CPU power mode

On Macs with the third-party HybridPM driver, the toolbar has a menu that sets the processor's energy preference:

| Mode | `debug.hybridpm.epp` |
|---|---|
| **Fast** | 0 |
| **Balanced** | 128 |
| **Power saving** | 192 |

A value set outside Pulse appears as **Custom**. macOS asks for an administrator password in its own window, and Pulse
never sees it. Pulse does not reapply the mode after a restart. Without the driver, the menu is hidden.

## Install

1. Download the `.dmg` file from the [latest release](https://github.com/totheuniversal/Pulse/releases/latest).
2. Open it and drag **Pulse** onto **Applications**.
3. Open Pulse from Applications. macOS blocks it the first time, because the app is not notarized by Apple.
   To allow it, go to **System Settings → Privacy & Security** and click **Open Anyway**.

To start Pulse with your Mac, add it in **System Settings → General → Login Items**.

## Requirements

- macOS 26 or later
- Xcode 26 or later, only if you build it yourself

Pulse was built and tested on an Intel Mac. It also compiles for Apple silicon but has not been tested there, and
its CPU clock, power and CPU temperature readings use Intel-only sources.
The test Mac had no CPU temperature sensor, so that reading is untested too.

## Build

Open `Pulse.xcodeproj` in Xcode and press Run, or build from the command line:

```bash
xcodebuild -project Pulse.xcodeproj -scheme Pulse -configuration Release -derivedDataPath build
open build/Build/Products/Release/Pulse.app
```

To make the installer, run `./scripts/make-dmg.sh`. It writes `dist/Pulse-<version>.dmg`.

## Where the numbers come from

| Reading | Source |
|---|---|
| CPU clock and power | The APERF, MPERF and energy registers, through the telemetry driver that ships with macOS |
| CPU and memory usage | Mach host statistics |
| CPU temperature | The SMC |
| GPU | The statistics the graphics driver publishes in the I/O Registry |
| Disk | Byte counters of the block storage drivers, without disk images |
| Network | Byte counters of the physical network interfaces, without VPN tunnels |

The clock is the true average over each interval, weighted by how busy each core was. An idle processor can
therefore read below 1 GHz.

## Good to know

- **A dash means this Mac does not publish that reading.** Pulse never estimates a missing value.
- Without a CPU temperature sensor, the menu bar shows the GPU temperature and labels it `GPU TEMP`.
- Graphics drivers choose how often they refresh. Some do it only once a second, whatever interval you pick.
- Pulse reads the CPU registers through `libIOReport`, which Apple does not document, and it runs without the App
  Sandbox. It is therefore not suitable for the Mac App Store.

## Project layout

```
Pulse/
  PulseApp.swift   App entry point: the window and the menu bar item
  Sensors/         One sampler per subsystem, and the C bridge to IOReport and the SMC
  Model/           Live state and the last minute of history
  Views/           Panels, charts and the menu bar
scripts/
  make-dmg.sh      Builds the installer
```
