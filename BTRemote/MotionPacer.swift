#if os(macOS)
    import Foundation

    /// evens out trackpad motion for a link slower than the trackpad
    ///
    /// A trackpad reports every 8 ms while a low energy host typically opens the connection every 15 ms, so connection events carry
    /// one or two samples in turn and the pointer moves in uneven steps. Spreading each sample over the next few milliseconds gives
    /// every connection event about the same share of the motion.
    @MainActor
    final class MotionPacer {
        private static let spread: TimeInterval = 0.007
        private static let step: TimeInterval = 0.005

        private let send: (Int8, Int8) -> Void
        private var timer: DispatchSourceTimer?
        /// motion still to be spread
        private var waiting = SIMD2<Double>.zero
        private var waitingUntil: TimeInterval = 0
        /// motion due now; fractions stay until they add up to whole counts
        private var due = SIMD2<Double>.zero

        init(send: @escaping (Int8, Int8) -> Void) {
            self.send = send
        }

        func start() {
            let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
            timer.schedule(deadline: .now(), repeating: Self.step, leeway: .microseconds(500))
            timer.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.tick(at: ProcessInfo.processInfo.systemUptime) }
            }
            timer.resume()
            self.timer = timer
        }

        func stop() {
            timer?.cancel()
            timer = nil
            waiting = .zero
            due = .zero
        }

        func add(dx: Int8, dy: Int8, at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
            waiting += SIMD2(Double(dx), Double(dy))
            waitingUntil = now + Self.spread
        }

        /// sends everything now, so a click lands where the pointer is
        func flush() {
            due += waiting
            waiting = .zero
            emit()
        }

        func tick(at now: TimeInterval) {
            let left = waitingUntil - now + Self.step
            guard left > Self.step * 1.2 else {
                flush()
                return
            }
            let share = waiting * (Self.step / left)
            waiting -= share
            due += share
            emit()
        }

        private func emit() {
            // nothing left to spread: what is due is a whole number apart from floating point error
            var whole = due.rounded(waiting == .zero ? .toNearestOrAwayFromZero : .towardZero)
            due -= whole
            while whole != .zero {
                let part = whole.clamped(lowerBound: SIMD2(repeating: -127), upperBound: SIMD2(repeating: 127))
                send(Int8(part.x), Int8(part.y))
                whole -= part
            }
        }
    }
#endif
