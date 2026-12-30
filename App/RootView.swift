import SwiftUI
import TradingClockCore

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            Tab(value: AppTab.markets) {
                MarketsView()
            } label: {
                Label {
                    Text(model.t("tabMarkets"))
                } icon: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                }
            }

            Tab(value: AppTab.settings) {
                SettingsView()
            } label: {
                Label {
                    Text(model.t("tabSettings"))
                } icon: {
                    Image(systemName: "gearshape")
                }
            }
        }
        .tint(model.theme.accent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .preferredColorScheme(model.theme.isDark ? .dark : .light)
        .sensoryFeedback(.selection, trigger: model.theme.id)
        .sensoryFeedback(.selection, trigger: model.lang)
    }
}
