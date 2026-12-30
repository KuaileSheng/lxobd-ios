import SwiftUI

struct BigGaugeTarget: Identifiable {
    let id: String
}

/// 单一全屏大表盘：上下滑 / 左右箭头切换指标
struct BigGaugeView: View {
    @EnvironmentObject var obd: ObdStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    static let keys = ["speed", "rpm", "coolant", "voltage", "fuel", "instant", "throttle", "load", "iat"]
    @State private var index: Int

    init(startKey: String) {
        let i = BigGaugeView.keys.firstIndex(of: startKey) ?? 0
        _index = State(initialValue: i)
    }

    private var key: String { BigGaugeView.keys[index] }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                HStack {
                    Text(Metrics.tileLabel(for: key, s: settings))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .padding(8)
                            .glassCircle()
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭大表盘")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer(minLength: 0)
                DialGaugeView(spec: Metrics.dial(for: key, live: obd.live, s: settings))
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Spacer(minLength: 0)

                HStack(spacing: 20) {
                    Button {
                        step(-1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .bold))
                            .padding(12)
                            .glassCircle()
                    }
                    .buttonStyle(.plain)
                    Text("\(index + 1) / \(BigGaugeView.keys.count)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                    Button {
                        step(1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 18, weight: .bold))
                            .padding(12)
                            .glassCircle()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 24)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 40)
                .onEnded { v in
                    if v.translation.height < -30 { step(1) }
                    else if v.translation.height > 30 { step(-1) }
                }
        )
    }

    private func step(_ d: Int) {
        let n = BigGaugeView.keys.count
        index = (index + d + n) % n
    }
}
