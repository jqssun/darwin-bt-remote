import Foundation

/// reports held back while the transmit queue is full, oldest first
struct PendingReports<Characteristic: AnyObject> {
    private var reports: [(data: Data, characteristic: Characteristic)] = []

    /// `merge` may fold a report into the newest one for the same characteristic; nil keeps both
    mutating func append(_ data: Data, for characteristic: Characteristic, merge: (Data, Data) -> Data?) {
        if let last = reports.last, last.characteristic === characteristic, let merged = merge(last.data, data) {
            reports[reports.count - 1].data = merged
        } else {
            reports.append((data, characteristic))
        }
    }

    /// sends in order until `send` finds the queue full again; true once nothing is left
    mutating func drain(_ send: (Data, Characteristic) -> Bool) -> Bool {
        while let next = reports.first {
            guard send(next.data, next.characteristic) else { return false }
            reports.removeFirst()
        }
        return true
    }

    mutating func removeAll() {
        reports.removeAll()
    }
}
