import Foundation

/// One of a week's workdays taken off, named by its place in the week rather than a date: work shifts can start
/// in the evening or after midnight, so "day 2" is the second workday however the calendar falls.
public struct DayOff: Equatable, Sendable {
    /// 1 to `WorkWeek.workdays`.
    public var day: Int
    public var reason: String
    public init(day: Int, reason: String) { self.day = day; self.reason = reason }
}

/// A target of hours to work between starting a week and ending it, in as many sessions as it takes. The week's
/// work is every work and overtime interval inside that span, so sessions don't need to know which week they're in.
public struct WorkWeek: Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var startedAt: Date
    public var endedAt: Date?
    /// The target before days off.
    public var targetSeconds: Double
    public var daysOff: [DayOff] = []
    /// Why the week was ended before reaching its target; nil when it was reached.
    public var endReason: String?

    public static let workdays = 5
    public static let defaultTargetHours = 40.0
    /// A weekly target is more than zero and at most a full week.
    public static func isValidTarget(hours: Double) -> Bool { hours.isFinite && hours > 0 && hours <= 168 }

    public init(targetSeconds: Double, now: Date) {
        self.targetSeconds = targetSeconds; startedAt = now
    }

    /// The hours one day off takes from the target: an equal share of it.
    public var dayOffSeconds: Double { targetSeconds / Double(Self.workdays) }
    /// The target after days off.
    public var effectiveTarget: Double { max(0, targetSeconds - Double(daysOff.count) * dayOffSeconds) }

    /// Work and overtime between the week's start and its end (or `now`), whichever sessions they belong to.
    public func worked(in sessions: [WorkLog], at now: Date) -> Double {
        let end = min(endedAt ?? now, now)
        return sessions.flatMap(\.intervals).filter(\.kind.isFocused).reduce(0) { total, item in
            total + max(0, min(item.end ?? now, end).timeIntervalSince(max(item.start, startedAt)))
        }
    }
    public func remaining(in sessions: [WorkLog], at now: Date) -> Double {
        max(0, effectiveTarget - worked(in: sessions, at: now))
    }
    public func targetReached(in sessions: [WorkLog], at now: Date) -> Bool { remaining(in: sessions, at: now) <= 0 }

    /// "Tue" for day 2: the weekday a workday falls on in a Monday-to-Friday week, as a reminder, not a date.
    public static func weekdayName(of day: Int) -> String {
        let names = Calendar(identifier: .gregorian).shortWeekdaySymbols
        return names[day % 7]
    }

    public mutating func takeDayOff(_ day: Int, reason: String) throws {
        guard endedAt == nil else { throw LockInError("This week has ended.") }
        guard (1...Self.workdays).contains(day) else { throw LockInError("Days off are numbered 1 to \(Self.workdays).") }
        guard !reason.isBlank else { throw LockInError("A day off needs a reason.") }
        guard !daysOff.contains(where: { $0.day == day }) else { throw LockInError("Day \(day) is already off.") }
        daysOff.append(DayOff(day: day, reason: reason.trimmed))
        daysOff.sort { $0.day < $1.day }
    }
    public mutating func cancelDayOff(_ day: Int) throws {
        guard endedAt == nil else { throw LockInError("This week has ended.") }
        guard daysOff.contains(where: { $0.day == day }) else { throw LockInError("Day \(day) isn't a day off.") }
        daysOff.removeAll { $0.day == day }
    }
    /// Ends the week. Before its target it needs a reason, as ending a session early does.
    public mutating func end(at now: Date, reason: String?, sessions: [WorkLog]) throws {
        guard endedAt == nil else { throw LockInError("This week has already ended.") }
        if !targetReached(in: sessions, at: now) {
            guard let reason, !reason.isBlank else {
                throw LockInError("\(WorkStats.format(remaining(in: sessions, at: now))) of this week's target is left. Ending it early needs a reason.")
            }
            endReason = reason.trimmed
        }
        endedAt = now
    }
}
