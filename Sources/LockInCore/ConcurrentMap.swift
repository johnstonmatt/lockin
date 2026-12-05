import Foundation

extension Collection where Element: Sendable {
    /// `transform` applied to each element, at most `limit` at a time, with results in the collection's order.
    /// The first error cancels the transforms still running.
    public func concurrentMap<T: Sendable>(limit: Int, _ transform: @escaping @Sendable (Element) async throws -> T) async throws -> [T] {
        let items = Array(self)
        var results = [T?](repeating: nil, count: items.count)
        try await withThrowingTaskGroup(of: (Int, T).self) { group in
            var next = 0
            func start() {
                let index = next
                group.addTask { (index, try await transform(items[index])) }
                next += 1
            }
            while next < Swift.min(Swift.max(limit, 1), items.count) { start() }
            while let (index, value) = try await group.next() {
                results[index] = value
                if next < items.count { start() }
            }
        }
        return results.map { $0! }
    }
}
