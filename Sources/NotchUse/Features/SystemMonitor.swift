import Darwin
import Foundation
import IOKit.ps
import SwiftUI

/// Live laptop stats: CPU load, memory used, CPU temperature and battery.
/// Sampled every 2 s while the notch is open (and once a minute otherwise),
/// so it costs almost nothing in the background.
final class SystemMonitor: ObservableObject {
    @Published private(set) var cpuUsage: Double?          // 0...1, all cores
    @Published private(set) var memoryUsed: UInt64 = 0     // bytes, same idea as Activity Monitor's "Memory Used"
    let memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published private(set) var cpuTemperature: Double?    // °C, nil if sensors unavailable
    @Published private(set) var thermalState: ProcessInfo.ThermalState = .nominal
    @Published private(set) var batteryPercent: Int?
    @Published private(set) var isCharging = false

    private var previousTicks: (busy: UInt64, total: UInt64)?
    private var timer: Timer?
    private let sensors = TemperatureSensors()

    var memoryFraction: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }

    func start(isExpanded: @escaping () -> Bool) {
        sample()
        var ticks = 0
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            ticks += 1
            if isExpanded() || ticks % 30 == 0 { self?.sample() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func sample() {
        sampleCPU()
        sampleMemory()
        cpuTemperature = sensors.cpuTemperature()
        thermalState = ProcessInfo.processInfo.thermalState
        sampleBattery()
    }

    // MARK: CPU — difference in kernel tick counters between two samples

    private func sampleCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let user = UInt64(info.cpu_ticks.0), system = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2), nice = UInt64(info.cpu_ticks.3)
        let busy = user + system + nice
        let total = busy + idle
        if let prev = previousTicks, total > prev.total {
            cpuUsage = Double(busy - prev.busy) / Double(total - prev.total)
        }
        previousTicks = (busy, total)
    }

    // MARK: Memory — app memory + wired + compressed, like Activity Monitor

    private func sampleMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let page = UInt64(vm_kernel_page_size)
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appMemory = internalPages > purgeable ? internalPages - purgeable : 0
        memoryUsed = (appMemory + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    // MARK: Battery

    private func sampleBattery() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            batteryPercent = nil
            return
        }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            batteryPercent = Int((Double(current) / Double(max) * 100).rounded())
            isCharging = desc[kIOPSIsChargingKey] as? Bool ?? false
            return
        }
        batteryPercent = nil  // desktop Mac
    }
}

/// Reads CPU die temperatures from the Apple Silicon thermal sensors through
/// IOKit's HID event system. These functions are exported by IOKit but not in
/// its public headers, so they're looked up at runtime; if any is missing
/// (or a future macOS blocks them) we simply report no temperature.
final class TemperatureSensors {
    private typealias CreateFn = @convention(c) (CFAllocator?) -> UnsafeMutableRawPointer?
    private typealias SetMatchingFn = @convention(c) (UnsafeMutableRawPointer, CFDictionary) -> Int32
    private typealias CopyServicesFn = @convention(c) (UnsafeMutableRawPointer) -> Unmanaged<CFArray>?
    private typealias CopyPropertyFn = @convention(c) (UnsafeRawPointer, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEventFn = @convention(c) (UnsafeRawPointer, Int64, Int32, Int64) -> UnsafeMutableRawPointer?
    private typealias GetFloatFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Double

    private static let temperatureEventType: Int64 = 15            // kIOHIDEventTypeTemperature
    private static let temperatureField: Int32 = 15 << 16           // IOHIDEventFieldBase(type)

    private var copyEvent: CopyEventFn?
    private var getFloat: GetFloatFn?
    private var cpuServices: [UnsafeRawPointer] = []
    private var servicesArray: CFArray?   // keeps the services alive

    init() {
        guard let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return }
        func load<T>(_ name: String, as: T.Type) -> T? {
            guard let sym = dlsym(iokit, name) else { return nil }
            return unsafeBitCast(sym, to: T.self)
        }
        guard let create = load("IOHIDEventSystemClientCreate", as: CreateFn.self),
              let setMatching = load("IOHIDEventSystemClientSetMatching", as: SetMatchingFn.self),
              let copyServices = load("IOHIDEventSystemClientCopyServices", as: CopyServicesFn.self),
              let copyProperty = load("IOHIDServiceClientCopyProperty", as: CopyPropertyFn.self),
              let copyEvent = load("IOHIDServiceClientCopyEvent", as: CopyEventFn.self),
              let getFloat = load("IOHIDEventGetFloatValue", as: GetFloatFn.self),
              let client = create(kCFAllocatorDefault) else {
            NSLog("NotchUse: temperature sensors unavailable (IOHID functions missing)")
            return
        }
        self.copyEvent = copyEvent
        self.getFloat = getFloat

        // Vendor page 0xff00, usage 5 = temperature sensors.
        _ = setMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        guard let services = copyServices(client)?.takeRetainedValue() else { return }
        servicesArray = services

        // Collect names, then prefer CPU die sensors ("tdie"), else CPU cluster sensors.
        var named: [(String, UnsafeRawPointer)] = []
        for i in 0..<CFArrayGetCount(services) {
            guard let service = CFArrayGetValueAtIndex(services, i) else { continue }
            let name = copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String ?? ""
            named.append((name, service))
        }
        let names = named.map(\.0)
        let preferred = named.filter { $0.0.localizedCaseInsensitiveContains("tdie") }
        let clusters = named.filter { $0.0.contains("ACC MTR") || $0.0.localizedCaseInsensitiveContains("CPU") }
        cpuServices = (preferred.isEmpty ? clusters : preferred).map(\.1)
        NSLog("NotchUse: \(names.count) temperature sensors, using \(cpuServices.count) for CPU")
    }

    /// Average of the CPU sensors, in °C.
    func cpuTemperature() -> Double? {
        guard let copyEvent, let getFloat, !cpuServices.isEmpty else { return nil }
        var readings: [Double] = []
        for service in cpuServices {
            guard let event = copyEvent(service, Self.temperatureEventType, 0, 0) else { continue }
            let value = getFloat(event, Self.temperatureField)
            Unmanaged<AnyObject>.fromOpaque(event).release()
            if value > 1, value < 130 { readings.append(value) }
        }
        guard !readings.isEmpty else { return nil }
        return readings.reduce(0, +) / Double(readings.count)
    }
}

// MARK: - View

struct SystemCard: View {
    @EnvironmentObject var system: SystemMonitor

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                MeterRow(symbol: "cpu", label: "CPU",
                         value: system.cpuUsage.map { "\(Int(($0 * 100).rounded()))%" } ?? "–",
                         fraction: system.cpuUsage ?? 0)
                MeterRow(symbol: "memorychip", label: "RAM",
                         value: String(format: "%.1f/%.0f GB",
                                       Double(system.memoryUsed) / 1_073_741_824,
                                       Double(system.memoryTotal) / 1_073_741_824),
                         fraction: system.memoryFraction)
                HStack(spacing: 10) {
                    temperature
                    Spacer(minLength: 0)
                    battery
                }
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .contentShape(Rectangle())
        .onTapGesture { openActivityMonitor() }
        .help("Open Activity Monitor")
    }

    private var temperature: some View {
        HStack(spacing: 3) {
            Image(systemName: "thermometer.medium")
            if let t = system.cpuTemperature {
                Text("\(Int(t.rounded()))°C")
            } else {
                Text(thermalLabel)
            }
        }
        .foregroundStyle(temperatureColor)
    }

    @ViewBuilder
    private var battery: some View {
        if let percent = system.batteryPercent {
            HStack(spacing: 3) {
                Image(systemName: system.isCharging ? "battery.100percent.bolt" : batterySymbol(percent))
                Text("\(percent)%")
            }
            .foregroundStyle(percent <= 20 && !system.isCharging ? Color.red : .white.opacity(0.85))
        }
    }

    private var thermalLabel: String {
        switch system.thermalState {
        case .nominal: return "Normal"
        case .fair: return "Warm"
        case .serious: return "Hot"
        case .critical: return "Critical"
        @unknown default: return "–"
        }
    }

    private var temperatureColor: Color {
        if let t = system.cpuTemperature {
            return t < 60 ? .green : t < 80 ? .yellow : .red
        }
        switch system.thermalState {
        case .nominal: return .green
        case .fair: return .yellow
        default: return .red
        }
    }

    private func batterySymbol(_ percent: Int) -> String {
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private func openActivityMonitor() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

/// "CPU            23%"  with a thin bar underneath, green → yellow → red.
struct MeterRow: View {
    let symbol: String
    let label: String
    let value: String
    let fraction: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 13)
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(tint)
                        .frame(width: max(4, geo.size.width * min(max(fraction, 0), 1)))
                        .animation(.easeOut(duration: 0.4), value: fraction)
                }
            }
            .frame(height: 5)
        }
    }

    private var tint: Color { fraction < 0.6 ? .green : fraction < 0.85 ? .yellow : .red }
}
