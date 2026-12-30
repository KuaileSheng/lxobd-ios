import SwiftUI
import UIKit

/// 横屏 HUD 镜像模式：大号数字车速 + 关键数据，内容左右镜像（反射到前挡风玻璃可读）
struct HUDView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(Metrics.speedText(obd.live, settings))
                    .font(.system(size: 190, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color(red: 0.30, green: 1.0, blue: 0.62))
                    .minimumScaleFactor(0.35)
                    .lineLimit(1)
                Text(settings.speedUnit)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))
                Spacer(minLength: 0)
                HStack(spacing: 44) {
                    hudStat("转速", Metrics.value(for: "rpm", live: obd.live, s: settings))
                    hudStat("水温", Metrics.value(for: "coolant", live: obd.live, s: settings))
                    hudStat("电压", Metrics.value(for: "voltage", live: obd.live, s: settings))
                }
                .padding(.bottom, 26)
            }
            .padding(.horizontal, 20)
            .scaleEffect(x: -1, y: 1)   // 镜像显示

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Text("退出")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .glassCapsule()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.trailing, 16)
                .padding(.top, 10)
                Spacer()
            }
        }
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func hudStat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.55))
            Text(value)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.9))
        }
    }
}
