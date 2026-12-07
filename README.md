# Power Monitor (macOS Widget)

A lightweight macOS Notification Center widget that reads live wall input, battery charge/discharge wattage, and system draw directly from `AppleSmartBattery` via `IOKit`.

## Build & Run
1. Open the `.xcodeproj` file in Xcode.
2. In **Signing & Capabilities**, choose your own Team and set unique Bundle Identifiers for both the host app and widget extension targets.
3. Select the app scheme (`My Mac`) and press `Cmd + R`.
4. Open **Notification Center → Edit Widgets** and add **Live Charging Wattage**.
