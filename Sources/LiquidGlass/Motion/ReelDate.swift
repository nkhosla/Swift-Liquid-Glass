import Foundation

public enum GlassDateReelMode: String, CaseIterable, Sendable { case datetime, date, time }

/// Gregorian local wall-clock values. ISO strings use no implicit UTC conversion.
struct ReelDate {
    typealias Segment = ReelSpec.Segment
    let mode: GlassDateReelMode
    let calendar: Calendar
    let locale: Locale
    let twelve: Bool
    let step: Int
    let minDate: Date?, maxDate: Date?
    let today: Date
    init(
        mode: GlassDateReelMode, locale: Locale, timeZone: TimeZone, hourCycle: Int?, step: Int, min: Date?, max: Date?,
        now: Date = Date()
    ) {
        self.mode = mode
        self.locale = locale
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.locale = locale
        self.calendar = cal
        let fmt = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "H"
        twelve = hourCycle.map { $0 == 12 } ?? (fmt.contains("a") || fmt.contains("h"))
        self.step = step > 0 && step <= 60 && 60 % step == 0 ? step : 1
        self.minDate = min
        self.maxDate = max
        today = now
    }
    func now() -> Date {
        var c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: today)
        c.minute = Int((Double(c.minute ?? 0) / Double(step)).rounded()) * step
        return calendar.date(from: c) ?? today
    }
    func string(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        switch mode {
        case .date: return day
        case .time: return time
        case .datetime: return day + "T" + time
        }
    }
    func parse(_ text: String) -> Date? {
        let parts = text.split(separator: "T", omittingEmptySubsequences: false)
        guard parts.count == (mode == .datetime ? 2 : 1) else { return nil }
        var c = calendar.dateComponents([.year, .month, .day], from: today)
        if mode != .time {
            let date = parts[0].split(separator: "-", omittingEmptySubsequences: false)
            guard date.map(\.count) == [4, 2, 2], let year = Int(date[0]), let month = Int(date[1]),
                let day = Int(date[2]),
                (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day)
            else { return nil }
            c.year = year
            c.month = month
            c.day = day
        }
        if mode != .date {
            let time = parts[parts.count - 1].split(separator: ":", omittingEmptySubsequences: false)
            guard time.map(\.count) == [2, 2], let hour = Int(time[0]), let minute = Int(time[1]),
                (0...23).contains(hour), (0...59).contains(minute)
            else { return nil }
            c.hour = hour
            c.minute = minute
        }
        guard let result = calendar.date(from: c), string(result) == text else { return nil }
        return result
    }
    func inRange(_ date: Date) -> Bool {
        let text = string(date)
        if let minDate, text < string(minDate) { return false }
        if let maxDate, text > string(maxDate) { return false }
        return true
    }
    func value(_ kind: Segment, on date: Date) -> Int {
        switch kind {
        case .year: return calendar.component(.year, from: date)
        case .month: return calendar.component(.month, from: date)
        case .day: return calendar.component(.day, from: date)
        case .hour:
            let h = calendar.component(.hour, from: date)
            return twelve ? (h + 11) % 12 + 1 : h
        case .minute: return calendar.component(.minute, from: date)
        case .dayPeriod: return calendar.component(.hour, from: date) / 12
        }
    }
    func changing(_ type: Segment, to number: Int, on date: Date) -> Date? {
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        switch type {
        case .year: parts.year = number
        case .month: parts.month = number
        case .day: parts.day = number
        case .hour: parts.hour = twelve ? number % 12 + 12 * value(.dayPeriod, on: date) : number
        case .minute: parts.minute = number
        case .dayPeriod: parts.hour = (parts.hour ?? 0) % 12 + 12 * number
        }
        if let y = parts.year, let m = parts.month, let d = parts.day,
            let first = calendar.date(from: .init(year: y, month: m, day: 1)),
            let days = calendar.range(of: .day, in: .month, for: first)?.count
        {
            parts.day = min(d, days)
        }
        guard let result = calendar.date(from: parts),
            value(type, on: result) == number
        else { return nil }
        if mode != .date && calendar.component(.hour, from: result) != parts.hour { return nil }
        return result
    }
    private func order(_ template: String, expected: [Segment]) -> [Segment] {
        let format = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: locale) ?? ""
        var quoted = false, out = [Segment]()
        for c in format {
            if c == "'" {
                quoted.toggle()
                continue
            }
            if quoted { continue }
            let kind: Segment
            switch c {
            case "y", "Y", "u": kind = .year
            case "L", "M": kind = .month
            case "d": kind = .day
            case "h", "H", "k", "K": kind = .hour
            case "m": kind = .minute
            case "a", "b", "B": kind = .dayPeriod
            default: continue
            }
            if expected.contains(kind) && !out.contains(kind) { out.append(kind) }
        }
        return out + expected.filter { !out.contains($0) }
    }
    func specs(_ date: Date) -> [ReelSpec] {
        var columns = [Segment]()
        if mode != .time { columns += order("yMd", expected: [.month, .day, .year]) }
        if mode != .date {
            columns += order(twelve ? "hm" : "Hm", expected: twelve ? [.hour, .minute, .dayPeriod] : [.hour, .minute])
        }
        let year = calendar.component(.year, from: today)
        let low = max(1, minDate.map { calendar.component(.year, from: $0) } ?? year - 100)
        let high = min(9999, maxDate.map { calendar.component(.year, from: $0) } ?? year + 20)
        return columns.map { kind in
            switch kind {
            case .month: return .init(id: kind, minimum: 1, count: 12, names: calendar.shortStandaloneMonthSymbols)
            case .year: return .init(id: kind, minimum: low, count: max(1, high - low + 1), cyclic: false)
            case .day:
                return .init(id: kind, minimum: 1, count: calendar.range(of: .day, in: .month, for: date)?.count ?? 31)
            case .hour: return .init(id: kind, minimum: twelve ? 1 : 0, count: twelve ? 12 : 24)
            case .minute: return .init(id: kind, minimum: 0, count: 60 / step, step: step)
            case .dayPeriod:
                return .init(
                    id: kind, minimum: 0, count: 2, cyclic: false, names: [calendar.amSymbol, calendar.pmSymbol])
            }
        }
    }
}
