import Foundation

/// `Elevate --headphones-report`: checks reading headphone batteries out of
/// System Information's Bluetooth list and when low-battery warnings fire.
/// Nothing here touches Bluetooth itself. Exits 1 if anything doesn't match.
enum HeadphonesReport {
    /// Shaped like `system_profiler SPBluetoothDataType -json` on macOS 14+.
    private static let sample = """
    {
      "SPBluetoothDataType": [
        {
          "controller_properties": { "controller_address": "11:22:33:44:55:66", "controller_state": "attrib_on" },
          "device_connected": [
            { "Bose QC Headphones": {
                "device_address": "AC:BF:71:12:34:56",
                "device_batteryLevelMain": "80%",
                "device_minorType": "Headphones"
            } },
            { "AirPods Pro": {
                "device_address": "F0:B3:EC:AA:BB:CC",
                "device_batteryLevelLeft": "64%",
                "device_batteryLevelRight": "71%",
                "device_batteryLevelCase": "100%"
            } },
            { "Car Speaker": {
                "device_address": "00:11:22:33:44:55",
                "device_minorType": "Loudspeaker"
            } },
            { "Old Headset": {
                "device_batteryLevel": 35
            } }
          ],
          "device_not_connected": [
            { "Bose QC Earbuds": {
                "device_address": "AC:BF:71:99:99:99",
                "device_batteryLevelMain": "50%"
            } }
          ]
        }
      ]
    }
    """

    static func text() -> (text: String, failed: Int) {
        var lines: [String] = []
        var failed = 0

        func check(_ label: String, _ got: Int?, _ want: Int?) {
            let ok = got == want
            if !ok { failed += 1 }
            let gotText = got.map(String.init) ?? "none"
            let wantText = want.map(String.init) ?? "none"
            lines.append("\(ok ? "ok  " : "FAIL") \(label): \(gotText)\(ok ? "" : " (want \(wantText))")")
        }

        let data = Data(sample.utf8)
        lines.append("Battery from System Information:")
        // IOBluetooth writes addresses as ac-bf-71-12-34-56.
        check("Bose by address", HeadphonesService.parseProfiler(data, address: "ac-bf-71-12-34-56", name: "Bose QC Headphones"), 80)
        check("Bose renamed", HeadphonesService.parseProfiler(data, address: "AC:BF:71:12:34:56", name: "My Headphones"), 80)
        check("AirPods take the lower bud", HeadphonesService.parseProfiler(data, address: "f0-b3-ec-aa-bb-cc", name: "AirPods Pro"), 64)
        check("speaker with no battery", HeadphonesService.parseProfiler(data, address: "00-11-22-33-44-55", name: "Car Speaker"), nil)
        check("number, matched by name", HeadphonesService.parseProfiler(data, address: "", name: "Old Headset"), 35)
        check("not connected", HeadphonesService.parseProfiler(data, address: "ac-bf-71-99-99-99", name: "Bose QC Earbuds"), nil)
        check("not JSON", HeadphonesService.parseProfiler(Data("nope".utf8), address: "x", name: "x"), nil)

        lines.append("")
        lines.append("Low-battery warnings (level, warned before -> warning):")
        check("80%, none yet", HeadphonesService.warning(at: 80, after: nil), nil)
        check("20%, none yet", HeadphonesService.warning(at: 20, after: nil), 20)
        check("18%, warned at 20", HeadphonesService.warning(at: 18, after: 20), nil)
        check("10%, warned at 20", HeadphonesService.warning(at: 10, after: 20), 10)
        check("7%, warned at 10", HeadphonesService.warning(at: 7, after: 10), nil)
        check("9%, none yet", HeadphonesService.warning(at: 9, after: nil), 10)

        lines.append("")
        lines.append("Names that count as headphones:")
        for (name, want) in [("Bose QC Headphones", true), ("Bose QC Ultra Earbuds", true), ("AirPods Pro", true),
                             ("WH-1000XM5", true), ("Magic Keyboard", false), ("Magic Mouse", false)] {
            let got = HeadphonesService.looksLikeHeadphones(name)
            if got != want { failed += 1 }
            lines.append("\(got == want ? "ok  " : "FAIL") \(name): \(got ? "yes" : "no")")
        }

        lines.append("")
        lines.append("Spin: starts at \(fmt(HeadphonesSpin.yaw(at: 0)))°, \(fmt(HeadphonesSpin.yaw(at: 0.5)))° after 0.5 s, \(fmt(HeadphonesSpin.yaw(at: 5)))° after 5 s")
        lines.append("")
        lines.append(failed == 0 ? "All passed" : "\(failed) failed")
        return (lines.joined(separator: "\n"), failed)
    }

    private static func fmt(_ value: Double) -> String {
        String(format: "%.0f", value)
    }
}
