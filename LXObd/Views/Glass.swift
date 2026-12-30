import SwiftUI

/// iOS 26+ Liquid Glass 风格辅助（iPhone 17 Pro / iOS 27 观感）
/// - 用编译器版本做编译期分支：Xcode 26+（Swift 6.2+）使用原生 glassEffect；
///   用旧的 Xcode 构建时自动退化为毛玻璃材质，保证也能编过。
#if compiler(>=6.2)
extension View {
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(glassValue(tint: tint, interactive: interactive),
                             in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(tint ?? Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    @ViewBuilder
    func glassCapsule(interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(glassValue(tint: nil, interactive: interactive), in: Capsule())
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }

    @ViewBuilder
    func glassCircle(interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(glassValue(tint: nil, interactive: interactive), in: Circle())
        } else {
            self.background(.ultraThinMaterial, in: Circle())
        }
    }

    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        }
    }
}

@available(iOS 26.0, *)
private func glassValue(tint: Color?, interactive: Bool) -> Glass {
    var g = Glass.regular
    if let t = tint { g = g.tint(t) }
    if interactive { g = g.interactive() }
    return g
}

#else

/// 旧工具链（无 iOS 26 SDK）回退实现：统一用毛玻璃材质
extension View {
    func glassCard(cornerRadius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false) -> some View {
        self.background(tint ?? Color(.secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
    func glassCapsule(interactive: Bool = false) -> some View {
        self.background(.ultraThinMaterial, in: Capsule())
    }
    func glassCircle(interactive: Bool = true) -> some View {
        self.background(.ultraThinMaterial, in: Circle())
    }
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
    }
}

#endif

/// 全屏背景：深色/浅色渐变 + 柔和色块光晕（给玻璃卡片提供透底，形成 Liquid Glass 层次）
struct AppBackground: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        ZStack {
            if settings.darkMode {
                LinearGradient(
                    colors: [
                        Color(red: 0.03, green: 0.05, blue: 0.08),
                        Color(red: 0.05, green: 0.10, blue: 0.14),
                        Color(red: 0.04, green: 0.06, blue: 0.10)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.93, green: 0.96, blue: 0.99),
                        Color(red: 0.88, green: 0.93, blue: 0.97),
                        Color(red: 0.92, green: 0.95, blue: 0.98)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
            GeometryReader { geo in
                Circle()
                    .fill(Color(red: 0.24, green: 0.86, blue: 0.52).opacity(settings.darkMode ? 0.22 : 0.26))
                    .frame(width: 340, height: 340)
                    .blur(radius: 90)
                    .position(x: geo.size.width * 0.12, y: geo.size.height * 0.10)
                Circle()
                    .fill(Color(red: 0.20, green: 0.55, blue: 0.98).opacity(settings.darkMode ? 0.22 : 0.20))
                    .frame(width: 320, height: 320)
                    .blur(radius: 90)
                    .position(x: geo.size.width * 0.96, y: geo.size.height * 0.70)
                Circle()
                    .fill(Color(red: 0.55, green: 0.35, blue: 0.95).opacity(settings.darkMode ? 0.14 : 0.12))
                    .frame(width: 260, height: 260)
                    .blur(radius: 80)
                    .position(x: geo.size.width * 0.86, y: geo.size.height * 0.16)
            }
        }
        .ignoresSafeArea()
    }
}
