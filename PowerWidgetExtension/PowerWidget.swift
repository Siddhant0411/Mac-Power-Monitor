//
//  PowerWidget.swift
//  MyApp
//
//  Created by Siddhant Sanghoi on 07/12/26.
//

import Foundation
import WidgetKit
import SwiftUI
import AppIntents
import IOKit

// MARK: - Instant Refresh Action
struct RefreshPowerIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Power Telemetry"

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: "LivePowerWidget")
        return .result()
    }
}

// MARK: - IOKit Telemetry Reader
struct PowerMetrics {
    let wallInW: Double
    let batteryW: Double
    let macDrawW: Double
    let adapterMaxW: Int
    let isPluggedIn: Bool
    let isCharging: Bool
    let batteryPct: Int
    let timestamp: Date

    static func read() -> PowerMetrics {
        let matching = IOServiceMatching("AppleSmartBattery")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != IO_OBJECT_NULL else {
            return empty()
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let status = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard status == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return empty()
        }

        let voltageMV = (dict["Voltage"] as? NSNumber)?.doubleValue ?? 0
        // int64Value preserves signed two's-complement negative mA while discharging
        let amperageMA = Double((dict["InstantAmperage"] as? NSNumber)?.int64Value ?? 0)

        let telemetry = dict["PowerTelemetryData"] as? [String: Any]
        let systemPowerInMW = (telemetry?["SystemPowerIn"] as? NSNumber)?.doubleValue ?? 0

        let adapter = dict["AdapterDetails"] as? [String: Any]
        let adapterMaxW = (adapter?["Watts"] as? NSNumber)?.intValue ?? 0

        let isPluggedIn = (dict["ExternalConnected"] as? Bool) ?? false
        let isCharging = (dict["IsCharging"] as? Bool) ?? false

        let curCap = (dict["CurrentCapacity"] as? NSNumber)?.doubleValue ?? 0
        let maxCap = (dict["MaxCapacity"] as? NSNumber)?.doubleValue ?? 100
        let batteryPct = maxCap > 0 ? Int((curCap / maxCap) * 100.0) : 0

        let wallInW = systemPowerInMW / 1000.0
        let batteryW = (voltageMV * amperageMA) / 1_000_000.0
        let macDrawW = max(0, wallInW - batteryW)

        return PowerMetrics(
            wallInW: wallInW,
            batteryW: batteryW,
            macDrawW: macDrawW,
            adapterMaxW: adapterMaxW,
            isPluggedIn: isPluggedIn,
            isCharging: isCharging,
            batteryPct: batteryPct,
            timestamp: Date()
        )
    }

    static func empty() -> PowerMetrics {
        PowerMetrics(
            wallInW: 0, batteryW: 0, macDrawW: 0,
            adapterMaxW: 0, isPluggedIn: false, isCharging: false,
            batteryPct: 0, timestamp: Date()
        )
    }
}

// MARK: - Timeline Provider
struct PowerEntry: TimelineEntry {
    let date: Date
    let metrics: PowerMetrics
}

struct PowerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PowerEntry {
        PowerEntry(date: Date(), metrics: PowerMetrics.read())
    }

    func getSnapshot(in context: Context, completion: @escaping (PowerEntry) -> Void) {
        completion(PowerEntry(date: Date(), metrics: PowerMetrics.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PowerEntry>) -> Void) {
        let now = Date()
        let entry = PowerEntry(date: now, metrics: PowerMetrics.read())
        // Request next periodic refresh in 5 minutes (OS enforces final budget)
        let nextUpdate = now.addingTimeInterval(300)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

// MARK: - Widget View
struct PowerWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: PowerEntry

    private var statusColor: Color {
        if entry.metrics.batteryW > 0.2 { return .green }
        if entry.metrics.isPluggedIn { return .blue }
        return .orange
    }

    var body: some View {
        let m = entry.metrics

        VStack(alignment: .leading, spacing: 8) {
            // Header + Manual Refresh Button
            HStack {
                Label(
                    m.isPluggedIn ? "Plugged In" : "On Battery",
                    systemImage: m.isPluggedIn ? "bolt.fill" : "battery.75percent"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusColor)

                Spacer()

                Button(intent: RefreshPowerIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .frame(width: 24, height: 24)
                        .background(.quaternary.opacity(0.6), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
            }

            if family == .systemSmall {
                // Compact layout: primary wattage + battery delta
                Spacer(minLength: 0)
                Text(String(format: "%.1f W", m.isPluggedIn ? m.wallInW : m.macDrawW))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.7)

                Text(m.isPluggedIn ? "Wall Input" : "System Draw")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                HStack {
                    Text(String(format: "Batt %+.1fW", m.batteryW))
                    Spacer()
                    Text("\(m.batteryPct)%")
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            } else {
                // Medium layout: full breakdown
                HStack(spacing: 12) {
                    metricBlock(title: "Wall In", value: String(format: "%.1f W", m.wallInW), accent: .primary)
                    metricBlock(title: "Battery", value: String(format: "%+.1f W", m.batteryW), accent: statusColor)
                    metricBlock(title: "Mac Draw", value: String(format: "%.1f W", m.macDrawW), accent: .primary)
                }

                Spacer(minLength: 0)

                HStack {
                    Text(m.adapterMaxW > 0 ? "Adapter Max: \(m.adapterMaxW)W" : "Adapter: None")
                    Spacer()
                    Text("Battery: \(m.batteryPct)%")
                    Text("•")
                    Text(m.timestamp.formatted(date: .omitted, time: .standard))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func metricBlock(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(accent)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Widget Entry Point
@main
struct LivePowerWidget: Widget {
    let kind: String = "LivePowerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PowerProvider()) { entry in
            PowerWidgetView(entry: entry)
        }
        .configurationDisplayName("Live Charging Wattage")
        .description("Shows live wall input, battery charge/discharge rate, and Mac power draw.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
