# LX OBD · iOS 版（v1.1）

把 LX04 原型 v1.1 的设计做成 **iPhone 原生 SwiftUI App**（自签 / 侧载用，不上架）。
BLE 直连 **Vgate iCar Pro 2S** 读 OBD 数据，iPhone 自带 GPS 记录真实行程轨迹，**MapKit** 显示地图。

> 本目录独立，不改动 `obdapp`（LX04 / Android 原型）。

## 功能（对应原型 v1.1）

| 模块 | 说明 |
|---|---|
| 主页 | 可自定义仪表盘：指针表（车速/转速/水温/电压/燃油/瞬时油耗/节气门/负荷/进气温度，SVG→SwiftUI Canvas 重绘）+ 数字格；编辑模式增删/缩放；4 套布局预设 |
| 行程 + 轨迹（合并页） | MapKit 地图（可拖动、双指缩放）；点选任意行程 → 地图自动缩放到该行程轨迹；回放（播放/暂停 + 拖动进度条）；**轨迹按速度着色**（蓝 0 → 绿 30 → 黄 60 → 橙 90 → 红 120+ km/h）；起点/当前位置/停车标记；本次行程统计、0-100、急加/急刹、评分 |
| 油耗 | 瞬时/平均/余量/消耗率/本次耗油/油费/本月统计；记一笔加油（里程表读数+金额+油价→升数与实测油耗）；实测油耗柱状图（Swift Charts）；加油记录列表 |
| 数据 | 温度 / 进气·动力 / 燃油·电气 三个分类 |
| 诊断 | 读故障码（存储/待定/永久）、清除故障码（二次确认）、读 VIN、导出日志（系统分享） |
| 设置 | 深色模式、压力/车速单位、5 项报警阈值 + 蜂鸣、油价、自动记录行程、熄火自动断开、自动连接、自动读码、精简轮询、定位权限入口 |

**与 LX04 原型的差异**
- 去掉「悬浮仪表」（iOS 不允许跨 App 悬浮窗）；报警改为 App 内横幅 + 系统提示音 + 振动。
- 地图由 OpenFreeMap/MapLibre 换成 **MapKit**（系统自带、国内高德数据、零依赖）；深色模式自动切暗色地图。
- 定位直接使用 **iPhone GPS（CoreLocation）**，不需要模拟数据；无 GPS 权限时轨迹为空并提示。
- 新增 BLE OBD 真实连接（CoreBluetooth），协议解析与 Android 版 `PidParser` 一致。
- 竖屏布局（iPhone）。

**界面风格（iPhone 17 Pro / iOS 27）**
- 采用 iOS 26 起的 **Liquid Glass** 设计语言：全屏深色渐变 + 柔光晕背景，内容卡片用原生 `glassEffect` 玻璃卡片，
  按钮用 `.buttonStyle(.glass / .glassProminent)`，地图上的徽标/回放条用玻璃胶囊，系统 TabView 自动是 iOS 26 的悬浮玻璃标签栏。
- 玻璃 API 需要 **Xcode 26+（Swift 6.2+ / iOS 26 SDK）** 编译，workflow 里已自动选择最新稳定 Xcode；
  用旧 Xcode 构建时会自动退化为毛玻璃材质（代码里用 `#if compiler(>=6.2)` 做了编译期回退），功能不受影响。

## 目录结构

```
obdios/
├─ project.yml                  # XcodeGen 工程描述（自动生成 .xcodeproj / Info.plist）
├─ .github/workflows/ios.yml    # GitHub Actions：macOS 云构建 → 未签名 IPA
├─ LXObd/
│  ├─ LXObdApp.swift            # App 入口 / 环境对象注入
│  ├─ Models.swift              # Trip / TripPoint / FuelRecord / LiveData / HomeWidget
│  ├─ PidParser.swift           # ELM327 响应解析 + OBD PID 公式（同 Android 版）
│  ├─ BleManager.swift          # CoreBluetooth：扫描 iCar Pro 2S(18F0/2AF0/2AF1) → ELM327 命令收发
│  ├─ LocationManager.swift     # CoreLocation：GPS 轨迹点（含速度），支持后台定位
│  ├─ ObdStore.swift            # 连接/初始化/轮询/衍生计算/行程/报警/熄火断开/DTC/VIN
│  ├─ TripStore.swift           # 历史行程 + 加油记录（JSON 持久化）
│  ├─ SettingsStore.swift       # 设置（UserDefaults）
│  ├─ Metrics.swift             # 格式化 / 表盘规格 / 组件目录 / 预设
│  ├─ Theme.swift               # 轨迹速度色标
│  └─ Views/
│     ├─ RootView.swift         # TabView（主页/行程/油耗/数据/诊断）
│     ├─ HomeView.swift         # 仪表盘 + 编辑 + 添加组件
│     ├─ Widgets.swift          # DialGaugeView（Canvas 指针表）/ TileView
│     ├─ TripView.swift         # 行程+轨迹合并页 + 回放
│     ├─ TripMapView.swift      # MKMapView 封装 + 速度着色 MKOverlayRenderer
│     ├─ FuelView.swift         # 油耗 + 加油记账 + Charts
│     ├─ DataView.swift         # 数据分类
│     ├─ DiagView.swift         # 诊断
│     └─ SettingsView.swift     # 设置
```

## 怎么构建 IPA（当前没有 Mac 也能做）

> 构建 iOS 安装包必须有 macOS + Xcode。最省事的办法是让 **GitHub Actions 的 macOS 云机器**帮你编译，产出**未签名 IPA**，再用手机上的 **baristore** 自签安装（免费 Apple ID 证书 7 天有效，到期重签即可；同一 Bundle ID 重签一般保留 App 数据）。

### A. GitHub Actions 云构建（推荐）

1. 在 GitHub 建一个仓库（私有/公开都行；公开仓库 Actions 免费额度更高）。
2. 在本目录初始化并推送：
   ```bash
   cd D:\Desktop\lx04\downloads\obdios
   git init
   git add .
   git commit -m "LX OBD iOS v1.1"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
   （也可以网页上传这些文件）
3. 推送后 GitHub 自动运行 `iOS Build (unsigned IPA)`；也可在仓库 **Actions → iOS Build (unsigned IPA) → Run workflow** 手动触发。
4. 运行完成后在该次运行的 **Artifacts** 里下载 `LXObd-unsigned-ipa`（zip），解压得到 `LXObd-unsigned.ipa`。
5. 把 IPA 传到 iPhone（AirDrop / iCloud Drive / 微信文件 / 数据线），用 **baristore** 导入 → 选择证书自签 → 安装。
   - Bundle ID 默认 `com.lx04.obd`，baristore 里可改（若提示冲突）。
   - 首次打开：设置 → 通用 → VPN与设备管理 → 信任开发者证书。

### B. 以后有 Mac 时（本地构建）

```bash
brew install xcodegen
cd obdios
xcodegen generate          # 生成 LXObd.xcodeproj 和 LXObd/Info.plist
open LXObd.xcodeproj       # Xcode 选真机运行（Signing 里选自己的 Apple ID 即可）
# 或命令行导出未签名 IPA（同 CI 步骤）：
xcodebuild -project LXObd.xcodeproj -scheme LXObd -configuration Release \
  -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

## 使用说明

1. 把 **iCar Pro 2S** 插到 508 的 OBD 口，打开手机蓝牙；App 启动会自动扫描（名称含 `IOS-VLINK` / `Vgate` / `iCar` 等）并连接，也主页右上角手动「连接 OBD」。
2. 连接成功后自动执行 `ATZ / ATE0 / ATL0 / ATS0 / ATH0 / ATSP0 / ATDPN`（期望 `A6` = ISO 15765-4 CAN 11/500），探测支持的 PID，然后开始轮询。
3. **定位**：首次会弹「使用期间」授权；要锁屏/后台继续记录轨迹，请到 设置 → 定位与轨迹 → 申请「始终」定位，并在系统设置里允许「始终」+ 精确位置。
4. 行程：连接后自动开始「本次行程」；熄火（电压<13V 且转速=0、车速=0 持续 5 分钟）自动断开并保存行程；也可在行程页手动「保存 / 新行程 / 清零」。
5. 行程页点选任意历史行程 → 地图显示该行程轨迹；▶ 回放或拖动进度条。
6. 诊断页可读/清故障码、读 VIN、导出日志；清除故障码前会二次确认。

## 已知限制 / 注意

- 免费自签证书 7 天过期，到期用 baristore 重签同一 Bundle ID 覆盖安装（数据一般保留）。
- iOS 后台限制：App 切到后台/锁屏后，BLE 轮询（bluetooth-central）与定位（location）可短时间继续，但长时间后台可能被系统挂起——**建议驾驶时保持 App 在前台**；轨迹记录在授权「始终」定位后可后台继续。
- 地图依赖 Apple 地图数据，需联网加载瓦片（无离线地图）。
- 油耗按 OBD 的燃油消耗率（PID 5E）或空气流量估算；实车是否支持 5E 取决于 ECU，不支持时自动用 MAF 公式回退。
- 尚未实现：深色/浅色以外的主题配色、多语言（仅简体中文）、加油记录删除、行程删除 UI（数据文件在 App 沙盒 `Application Support/LXObd/`）。

## 后续可做

- 用 baristore 装好验证后：接入真实 OBD 测试 `ATDPN`/PID 列表；按实车调整 PID 轮询顺序。
- 行程/加油记录删除与导出（GPX / CSV）。
- Live Activity（锁屏显示车速/行程）替代原悬浮窗。
