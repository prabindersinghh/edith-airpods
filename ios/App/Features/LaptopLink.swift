import Foundation
import Network

/// Talks to EDITH Desk (desk/edith_desk.py) on your laptop over Wi-Fi.
/// Head mouse: AirPods head motion moves the laptop's pointer (UDP, ~30 packets a second).
/// Commands: "on my laptop open chrome", "on my laptop type hello", "next slide".
final class LaptopLink {
    var host = ""      // e.g. 192.168.1.20
    var code = ""      // pairing code shown by EDITH Desk
    var sensitivity = 1.0
    private(set) var mouseOn = false

    private var udp: NWConnection?
    private var lastYaw: Double?
    private var lastPitch: Double?
    private var lastSend = Date.distantPast
    private var accX = 0.0, accY = 0.0
    static let port: UInt16 = 8765

    var isConfigured: Bool { !host.trimmingCharacters(in: .whitespaces).isEmpty && !code.isEmpty }

    func setMouse(_ on: Bool) {
        mouseOn = on && isConfigured
        lastYaw = nil
        lastPitch = nil
        if mouseOn {
            let c = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: Self.port)!, using: .udp)
            c.start(queue: .global(qos: .userInteractive))
            udp = c
        } else {
            udp?.cancel()
            udp = nil
        }
    }

    /// Every head-motion sample (radians).
    func angles(yaw: Double, pitch: Double) {
        guard mouseOn else { return }
        defer { lastYaw = yaw; lastPitch = pitch }
        guard let ly = lastYaw, let lp = lastPitch else { return }
        var dy = yaw - ly
        if dy > .pi { dy -= 2 * .pi } else if dy < -.pi { dy += 2 * .pi }
        let dp = pitch - lp
        // Turning right moves right; looking down moves down. ~1500 px per radian at 1x.
        accX += -dy * 1500 * sensitivity
        accY += -dp * 1500 * sensitivity
        guard Date().timeIntervalSince(lastSend) > 0.033 else { return }
        lastSend = Date()
        let x = Int(accX.rounded()), y = Int(accY.rounded())
        accX -= Double(x); accY -= Double(y)
        guard x != 0 || y != 0 else { return }
        send("M \(code) \(x) \(y)")
    }

    func click(double: Bool = false) { send("C \(code) \(double ? 2 : 1)") }

    private func send(_ s: String) {
        udp?.send(content: s.data(using: .utf8), completion: .contentProcessed { _ in })
    }

    /// Sends a spoken command; EDITH Desk replies with a short line to speak.
    func command(_ text: String) async -> String {
        guard isConfigured else {
            return "Your laptop isn't paired. Run EDITH Desk on the laptop and enter its address and code in EDITH's settings."
        }
        guard let url = URL(string: "http://\(host.trimmingCharacters(in: .whitespaces)):\(Self.port)/command") else {
            return "That laptop address doesn't look right."
        }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.timeoutInterval = 8
        r.setValue(code, forHTTPHeaderField: "X-Edith-Code")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["text": text])
        do {
            let (data, resp) = try await URLSession.shared.data(for: r)
            let reply = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["say"] as? String
            if (resp as? HTTPURLResponse)?.statusCode == 403 { return "The laptop rejected the pairing code." }
            return reply ?? "Done."
        } catch {
            return "I can't reach your laptop. Check that it's on the same Wi-Fi and EDITH Desk is running."
        }
    }
}
