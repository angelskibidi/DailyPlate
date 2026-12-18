import Foundation

enum WeightUnit: String, CaseIterable {
    case pounds = "lb", kilograms = "kg"
    func toKilograms(_ value: Double) -> Double { self == .pounds ? value * 0.45359237 : value }
    func display(_ kilograms: Double) -> Double { self == .pounds ? kilograms / 0.45359237 : kilograms }
}

enum WeightDay {
    static func stamp(_ date: Date, zone: TimeZone = .current) -> Date {
        convert(date, from: zone, to: .gmt)
    }

    static func localDate(_ stamp: Date, zone: TimeZone = .current) -> Date {
        convert(stamp, from: .gmt, to: zone)
    }

    private static func convert(_ date: Date, from: TimeZone, to: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = from
        var parts = calendar.dateComponents([.year, .month, .day], from: date)
        calendar.timeZone = to
        parts.hour = 12
        return calendar.date(from: parts)!
    }
}

#if canImport(SwiftData)
import SwiftData

@Model
final class WeightRecord {
    @Attribute(.unique) var day: Date
    var kilograms: Double

    init(day: Date, kilograms: Double) {
        self.day = day
        self.kilograms = kilograms
    }
}
#endif
