import SwiftUI

/// 首次启动引导：说明蓝牙 / 定位用途后再请求权限
struct OnboardingView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var location: LocationManager

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                Spacer(minLength: 8)
                Image(systemName: "car.side.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(DS.accent)
                    .frame(width: 86, height: 86)
                    .glassCircle()
                Text("欢迎使用 LX OBD")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("连接 OBD 适配器，查看实时数据、记录行程与油耗")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 12) {
                    featureRow("bolt.horizontal.circle", "蓝牙连接",
                               "连接 Vgate iCar Pro 2S 读取发动机数据、故障码与油耗")
                    featureRow("location.circle", "定位与轨迹",
                               "使用 iPhone GPS 记录行车轨迹；后台记录需选择“始终允许”")
                    featureRow("lock.shield", "数据仅保存在本机",
                               "行程、加油记录与设置均存放在本机，不上传服务器")
                }
                .padding(14)
                .glassCard(cornerRadius: 24)

                Spacer(minLength: 8)

                Button {
                    location.requestPermission()
                    settings.onboardingDone = true
                } label: {
                    Text("继续")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .glassButton(prominent: true)
                .tint(DS.accent)

                Button("暂不授权，稍后在设置中开启") {
                    settings.onboardingDone = true
                }
                .font(.system(size: 13))
                .foregroundColor(.secondary)

                Text("继续后系统会询问定位权限；蓝牙权限将在首次连接时询问")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
    }

    private func featureRow(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(DS.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 12.5)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
