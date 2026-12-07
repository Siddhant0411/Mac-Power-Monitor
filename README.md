# Mac Power Monitor

A lightweight, native macOS Notification Center widget built with **SwiftUI**, **WidgetKit**, and **IOKit** that displays live charging wattage, battery charge/discharge rate, and real-time Mac system power draw—with zero third-party dependencies and no `sudo` required.

## Features

* **Wall Input (W):** Live wattage entering the Mac from the connected charger (`SystemPowerIn`).
* **Battery Rate (W):** Real-time charge (`+`) or discharge (`-`) wattage flowing in or out of the battery.
* **Mac Draw (W):** Active power consumed by the laptop itself (`Wall Input − Battery Rate`).
* **Adapter Details & Status:** Negotiated maximum charger wattage, plugged-in / on-battery indicator, battery percentage, and last-updated timestamp.
* **One-Click Manual Refresh:** Interactive refresh button powered by `AppIntents` to poll `IOKit` on demand without waiting for macOS's background refresh budget.
* **Two Widget Sizes:**
  * **Small:** Primary wattage (Wall Input when plugged in, System Draw on battery), battery delta, and battery percentage.
  * **Medium:** Side-by-side breakdown of Wall In, Battery, Mac Draw, Adapter Max, battery level, and update timestamp.
* **Sandboxed & Lightweight:** Runs natively inside macOS's App Sandbox without root privileges or background helper daemons.

## How It Works

The widget queries macOS's `AppleSmartBattery` registry entry directly via `IOKit` (`IORegistryEntryCreateCFProperties`) and computes real-time telemetry:

| Metric | Source Property | Formula |
| :--- | :--- | :--- |
| **Wall In** | `PowerTelemetryData.SystemPowerIn` (mW) | `SystemPowerIn / 1000` |
| **Battery** | `Voltage` (mV) & `InstantAmperage` (mA, signed `Int64`) | `(Voltage × InstantAmperage) / 1,000,000` |
| **Mac Draw** | Derived | `max(0, Wall In − Battery)` |
| **Adapter Max** | `AdapterDetails.Watts` | Negotiated brick/cable maximum (W) |

> **Note on signed amperage:** When discharging, `AppleSmartBattery` reports `InstantAmperage` as a two's-complement negative value. Reading it via `NSNumber.int64Value` preserves the negative sign cleanly.

## Requirements

* **macOS** (Apple Silicon Mac recommended for `SystemPowerIn` wall-input telemetry; Intel Macs still display battery charge/discharge wattage)
* **Xcode** installed (for `xcodebuild` and the macOS SDK)

## Build & Install (CLI)

1. **Clone the repository:**
   ```zsh
   git clone [https://github.com/Siddhant0411/Mac-Power-Monitor.git](https://github.com/Siddhant0411/Mac-Power-Monitor.git)
   cd Mac-Power-Monitor
   ```

2. **Build the app and widget extension with local ad-hoc signing:**
   ```zsh
   PROJ=$(ls -d *.xcodeproj | head -n 1)
   xcodebuild \
     -project "$PROJ" \
     -scheme MyApp \
     -configuration Release \
     -derivedDataPath ./build \
     CODE_SIGN_STYLE=Manual \
     CODE_SIGN_IDENTITY="-" \
     DEVELOPMENT_TEAM="" \
     build
   ```
   *(If macOS requires your Apple Development team instead of ad-hoc signing, replace the three signing flags with `DEVELOPMENT_TEAM=YOUR_TEAM_ID -allowProvisioningUpdates`.)*

3. **Install to `/Applications` and register the widget:**
   ```zsh
   APP_PATH=$(ls -d ./build/Build/Products/Release/*.app | head -n 1)
   APP_NAME=$(basename "$APP_PATH")

   rm -rf "/Applications/$APP_NAME"
   cp -R "$APP_PATH" /Applications/

   /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$APP_NAME"
   open -a "/Applications/$APP_NAME"
   killall chronod NotificationCenter 2>/dev/null
   ```

4. **Pin the widget in Notification Center:**
   Click the **Date & Time** in the top-right corner of the menu bar → **Edit Widgets** → search for **Power Monitor** (or **Live Charging Wattage**) → add the Small or Medium widget → click **Done**. *(macOS does not expose a CLI command to pin widgets.)*

## Project Structure

```text
├── MyApp/                     # Lightweight SwiftUI host container app
└── PowerWidgetExtension/
    ├── Assets.xcassets        # Widget assets
    ├── Info.plist             # Extension configuration
    └── PowerWidget.swift      # IOKit reader, AppIntent refresh, TimelineProvider & SwiftUI views
```

## Troubleshooting & Uninstall (CLI)

* **Verify widget registration:**
  ```zsh
  pluginkit -m -D -v | grep -i PowerWidget
  ```
* **Force-refresh Notification Center if the widget does not appear:**
  ```zsh
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Power Monitor.app"
  open -a "/Applications/Power Monitor.app"
  killall chronod NotificationCenter 2>/dev/null
  ```
* **Uninstall completely:**
  ```zsh
  rm -rf "/Applications/Power Monitor.app"
  killall chronod NotificationCenter 2>/dev/null
  ```

## Limitations

* **WidgetKit refresh throttling:** macOS limits automatic WidgetKit background refreshes to roughly every 5–15 minutes to save battery. Click the **circular refresh icon** in the widget's top-right corner for an instant reading.
* **Source-only distribution:** Apps signed locally or with a free Personal Team are not notarized, so macOS Gatekeeper blocks pre-built `.app` downloads on other Macs. Building from source via `xcodebuild` avoids Gatekeeper prompts.

## License

MIT
