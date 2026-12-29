import SwiftUI
import TVCore

/// Compatibility placeholders only. Seasonal colors and decorations live in ColorThemes.
struct FestivalBanner: View {
    let festival: FestivalFeed.Festival
    var large = false
    var body: some View { EmptyView() }
}
struct FestivalShelf: View {
    var gutter = DiscoverLayout.gutter
    var body: some View { EmptyView() }
}
struct FestivalSectionPage: View {
    var body: some View { EmptyView() }
}
struct FestivalPage: View {
    let festival: FestivalFeed.Festival
    var body: some View { EmptyView() }
}

struct HolidayThemesGroup: View {
    @State private var festivals = Festivals.shared
    var body: some View {
        SettingsGroup(footer: footer) {
            #if os(tvOS)
            TVSettingsToggle(title: L10n.text("Holidays"), isOn: $festivals.enabled)
            if festivals.enabled {
                TVSettingsToggle(title: L10n.text("Holiday Themes"), isOn: $festivals.dressesUp)
            }
            #else
            Toggle(isOn: $festivals.enabled) {
                FormLabel(symbol: "gift.fill", tint: Brand.rose, title: L10n.text("Holidays"))
            }
            .settingsSwitch()
            .accessibilityIdentifier("colorTheme.holidaysOn")
            if festivals.enabled {
                Toggle(isOn: $festivals.dressesUp) {
                    FormLabel(symbol: "paintpalette.fill", tint: .purple, title: L10n.text("Holiday Themes"))
                }
                .settingsSwitch()
                .accessibilityIdentifier("colorTheme.holidays")
            }
            #endif
        }
    }

    private var footer: String {
        L10n.resolvedLanguage().hasPrefix("zh") ? "节日期间自动使用节日配色和装饰，结束后恢复原主题；也可以手动选择喜欢的节日主题。" : "Holiday colors and decorations appear while the holiday lasts, then your usual theme returns."
    }
}
