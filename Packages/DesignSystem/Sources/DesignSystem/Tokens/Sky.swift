import SwiftUI

/// The color of a moment: phase of the day × how the weather looked. The app's only source of color.
/// Each sky picks its own text color, checked for contrast against every stop.
public struct Sky: Sendable, Hashable {
    public enum Phase: String, Sendable, CaseIterable {
        case dawn, day, goldenHour, dusk, night
    }

    /// Weather grouped by how it changes the light, not by meteorology.
    public enum Condition: String, Sendable, CaseIterable {
        case clear      // clear, windy
        case cloudy
        case wet        // rain, snow
        case heavy      // storm, fog
    }

    public let phase: Phase?
    public let condition: Condition

    public init(phase: Phase?, condition: Condition) {
        self.phase = phase
        self.condition = condition
    }

    /// No time or weather known: a warm neutral, never a guess.
    public static let unknown = Sky(phase: nil, condition: .clear)

    public static var all: [Sky] {
        Phase.allCases.flatMap { phase in Condition.allCases.map { Sky(phase: phase, condition: $0) } } + [.unknown]
    }

    public var stops: [RGB] { palette.stops.map(RGB.init(hex:)) }
    public var foregroundRGB: RGB { RGB(hex: palette.foreground) }
    public var foreground: Color { foregroundRGB.color }
    public var isDark: Bool { foregroundRGB.luminance > 0.5 }

    /// Top-leading to bottom: the darker part of the sky sits up, where a real sky darkens.
    public var gradient: LinearGradient {
        LinearGradient(colors: stops.map(\.color), startPoint: .topLeading, endPoint: .bottom)
    }

    private var palette: (stops: [UInt32], foreground: UInt32) {
        let white: UInt32 = 0xFFFFFF
        switch (phase, condition) {
        case (nil, _): return ([0xE7E1DA, 0xF5F1EC], 0x2A221D)

        case (.dawn, .clear): return ([0x7F7BD6, 0xE79AC0, 0xFFC79A], 0x2A1F45)
        case (.dawn, .cloudy): return ([0x8A7FB8, 0xD4A3C3, 0xF2D2C4], 0x2A1F45)
        case (.dawn, .wet): return ([0x8F98C2, 0xC0B6D6, 0xE6D6DC], 0x262447)
        case (.dawn, .heavy): return ([0x433F75, 0x7B6E9E], white)

        case (.day, .clear): return ([0x4EA2EE, 0x9BD3FA, 0xD8F0FF], 0x0A2A4A)
        case (.day, .cloudy): return ([0x9FB2E3, 0xC8D3F2, 0xEDE6F2], 0x1C2752)
        case (.day, .wet): return ([0x6E95AE, 0xA4C3CF, 0xD3E4E6], 0x0F2733)
        case (.day, .heavy): return ([0x4C5A80, 0x76839F], white)

        case (.goldenHour, .clear): return ([0xFFC15E, 0xFF8A4C, 0xF0546A], 0x3A120A)
        case (.goldenHour, .cloudy): return ([0xF6B784, 0xE8918F, 0xB98FC4], 0x3A1525)
        case (.goldenHour, .wet): return ([0xE3B596, 0xC39AB0, 0x9C9CC4], 0x2E1630)
        case (.goldenHour, .heavy): return ([0x8E5C62, 0x5A4C7A], white)

        case (.dusk, .clear): return ([0x2A2470, 0x8B3F9C, 0xD94F66, 0xD9653F], white)
        case (.dusk, .cloudy): return ([0x36336E, 0x7E4E92, 0xC0607A], white)
        case (.dusk, .wet): return ([0x2C3160, 0x5E5486, 0x8A6390], white)
        case (.dusk, .heavy): return ([0x1F1840, 0x4A2E66], white)

        case (.night, .clear): return ([0x08103F, 0x22328F, 0x4B3CA0], white)
        case (.night, .cloudy): return ([0x1A1E3E, 0x3A3F6E], white)
        case (.night, .wet): return ([0x10202E, 0x24475A], white)
        case (.night, .heavy): return ([0x150F2E, 0x3A2560], white)
        }
    }
}

extension Sky: CustomStringConvertible {
    public var description: String {
        phase.map { "\($0.rawValue) \(condition.rawValue)" } ?? "unknown"
    }
}
