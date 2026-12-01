// Text size: the system's on iPhone and iPad, a setting of our own on the Mac.
//
// iOS scales every text style with Settings > Display & Brightness > Text
// Size (Dynamic Type). macOS has no such setting for SwiftUI apps, and it
// ignores `.dynamicTypeSize` (a body Text renders 16 points tall at every
// size), so the Mac app sizes each style itself: the style's own point size
// times the scale chosen in Settings.

import SwiftUI

#if os(macOS)
    import AppKit
#endif

/// The Mac app's text size setting.
public enum TextScale {
    /// The `UserDefaults` key holding the multiplier.
    public static let key = "textScale"
    /// The choices Settings offers, smallest first.
    public static let choices: [(label: String, value: Double)] = [
        ("Default", 1), ("Large", 1.15), ("Larger", 1.3), ("Largest", 1.5),
    ]

    #if os(macOS)
        /// A text style's point size on the Mac, before scaling.
        ///
        /// :param style: The SwiftUI text style.
        /// :return: AppKit's size for the matching style.
        static func pointSize(_ style: Font.TextStyle) -> CGFloat {
            let ns: NSFont.TextStyle =
                switch style {
                case .largeTitle: .largeTitle
                case .title: .title1
                case .title2: .title2
                case .title3: .title3
                case .headline: .headline
                case .subheadline: .subheadline
                case .callout: .callout
                case .footnote: .footnote
                case .caption: .caption1
                case .caption2: .caption2
                default: .body
                }
            return NSFont.preferredFont(forTextStyle: ns).pointSize
        }
    #endif
}

extension View {
    /// A text style that follows the reader's text size: Dynamic Type on
    /// iPhone and iPad, the Text size setting on the Mac.
    ///
    /// :param style: The text style.
    /// :param design: The font design, such as `.serif` or `.monospaced`.
    /// :param weight: The weight; the Mac's headline is bold when none is given.
    /// :param italic: Whether the text is italic.
    func kpFont(
        _ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil,
        italic: Bool = false
    ) -> some View {
        modifier(ScaledFont(style: style, design: design, weight: weight, italic: italic))
    }

    /// The Mac's scaled body font for text with no style of its own; on
    /// iPhone and iPad, nothing.
    public func kpBaseFont() -> some View {
        modifier(ScaledBaseFont())
    }
}

private struct ScaledFont: ViewModifier {
    let style: Font.TextStyle
    let design: Font.Design?
    let weight: Font.Weight?
    let italic: Bool
    #if os(macOS)
        @AppStorage(TextScale.key) private var scale = 1.0
    #endif

    func body(content: Content) -> some View {
        #if os(macOS)
            let font = Font.system(
                size: TextScale.pointSize(style) * scale,
                weight: weight ?? (style == .headline ? .bold : nil), design: design)
        #else
            let font = Font.system(style, design: design, weight: weight)
        #endif
        return content.font(italic ? font.italic() : font)
    }
}

private struct ScaledBaseFont: ViewModifier {
    #if os(macOS)
        @AppStorage(TextScale.key) private var scale = 1.0
    #endif

    func body(content: Content) -> some View {
        #if os(macOS)
            content.font(.system(size: TextScale.pointSize(.body) * scale))
        #else
            content
        #endif
    }
}
