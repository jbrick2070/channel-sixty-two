import Foundation
import Network

/// Asks NIST, the US standards lab, for the exact time. One request per start.
/// NIST's rule: never more than one request every four seconds.
@MainActor @Observable
final class AtomicClock {
    enum State: Equatable { case asking, answered, noAnswer }

    static let shared = AtomicClock()
    private(set) var state: State = .asking
    /// Seconds to add to this device's clock to get the exact time.
    private(set) var offset: Double = 0
    private(set) var roundTrip: Double = 0
    private var asked = false

    /// The corrected time.
    var now: Date { Date().addingTimeInterval(offset) }

    func ask() {
        guard !asked else { return }
        asked = true
        Task {
            // Answers more than ten minutes off are ignored: more likely a broken reply than a broken clock.
            if let answer = await Self.query(host: Offline.pretend ? "offline.invalid" : "time.nist.gov"), abs(answer.offset) < 600 {
                offset = answer.offset
                roundTrip = answer.roundTrip
                state = .answered
            } else {
                state = .noAnswer
            }
        }
    }

    // intro:begin atomic
    /// One 48-byte question over UDP, one 48-byte answer from an atomic clock.
    static func query(host: NWEndpoint.Host) async -> (offset: Double, roundTrip: Double)? {
        let line = NWConnection(host: host, port: 123, using: .udp)
        defer { line.cancel() }
        return await withCheckedContinuation { reply in
            let once = Once(reply)
            line.stateUpdateHandler = { state in
                guard case .ready = state else { return }
                let sent = Date().timeIntervalSince1970
                line.send(content: Data([0x23]) + Data(count: 47), completion: .idempotent)
                line.receiveMessage { data, _, _, _ in
                    let back = Date().timeIntervalSince1970
                    guard let data, data.count >= 48 else { return once.finish(nil) }
                    let arrived = seconds(in: data, at: 32), left = seconds(in: data, at: 40)
                    let offset = ((arrived - sent) + (left - back)) / 2
                    once.finish((offset, (back - sent) - (left - arrived)))
                }
            }
            line.start(queue: .global(qos: .userInitiated))
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { once.finish(nil) }
        }
    }
    // intro:end

    /// NTP time: seconds since 1900 in the first four bytes, the fraction in the next four.
    private nonisolated static func seconds(in data: Data, at index: Int) -> Double {
        func word(_ i: Int) -> Double { data[data.startIndex + i ..< data.startIndex + i + 4].reduce(0) { $0 * 256 + Double($1) } }
        return word(index) - 2_208_988_800 + word(index + 4) / 4_294_967_296
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var reply: CheckedContinuation<(offset: Double, roundTrip: Double)?, Never>?
        init(_ reply: CheckedContinuation<(offset: Double, roundTrip: Double)?, Never>) { self.reply = reply }
        func finish(_ value: (offset: Double, roundTrip: Double)?) {
            lock.lock(); defer { lock.unlock() }
            reply?.resume(returning: value)
            reply = nil
        }
    }
}
