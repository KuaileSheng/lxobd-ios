# LX OBD · iOS 版（v1.3）

把 LX04 原型的设计做成 **iPhone 原生 SwiftUI App**（自签 / 侧载用，不上架）。
BLE 直连 **Vgate iCar Pro 2S** 读 OBD 数据，iPhone 自带 GPS 记录真实行程轨迹，**MapKit** 显示地图。

> 本目录独立，不改动 `obdapp`（LX04 / Android 原型）。

## v1.3 更新（原 v1.3 + v1.4 合并为一个版本）

| 模块 | 说明 |
|---|---|
| 加油记录 | 支持**编辑 / 删除**（行尾 `•••` 菜单 + 长按菜单 + 删除二次确认）；编辑含日期、里程、金额、油价；里程区间校验；图表/本月统计/`lastOdo` 即时重算 |
| 油价 | **默认跟随最后一次加油记录油价**，可在设置中关闭跟随并手动修改，或一键恢复跟随 |
| 性能测试 | **刹车测试起始速度可自定义**（预设 60/80/100/120 + 20–200 步进 5）；标题/状态/按钮动态变为“X-0”；最佳成绩按速度分别保存；首次安全确认；中途加速判无效 |
| 驾驶安全 | 车速 > 5 km/h 锁定自定义/设置/清除故障码并提示；驾驶舱与 HUD 保持屏幕常亮；横屏驾驶舱可退出、可关闭自动进入/隐藏标签栏 |
| 自动行程健壮性 | 熄火等待期间 BLE 断开保留熄火时刻；自动重连最多 4 次、总窗口 ≤ 90 秒，失败自动保存当前行程不再无限重连；**点火/熄火判定电压可调**（默认 13.3V / 13.0V） |
| 行程管理 | 保存后自动反向地理编码命名（起点 → 终点）；**行程详情页**（速度曲线、改名、删除、GPX/CSV 导出）；行程列表支持详情/删除菜单 |
| 数据增强 | **数据记录**（每 1 秒写 CSV，最长 30 分钟 / 5 万行，文件分享/删除，与性能测试互斥）；**电压历史与充电健康**（曲线 + 健康提示）；**自定义 PID**（Mode 01/22、字节/有符号/公式 a·raw+b、测试读取、自动停用、数据页展示） |
| 系统集成 | **Live Activity / 灵动岛 / 锁屏**（行程记录状态、里程、时长、均油耗、电压；点击打开行程页）；**WidgetKit 小组件**（主屏 small/medium、锁屏圆形/矩形、StandBy、**CarPlay 左侧 systemSmall**）；**App Intents / Siri 快捷指令**（查询行程状态、打开 App 读故障码）；`lxobd://trip` URL Scheme |
| 外观与引导 | 夜间调光（关/开/自动 19:00–6:00）；首次启动引导（解释蓝牙/定位用途后再请求权限）；App 图标；空状态组件、全局 Toast、设置二级页（报警阈值 / 性能记录）；VoiceOver 标签合并、44pt 命中区、关闭动效跟随 Reduce Motion |
| 限制 | CarPlay 仅展示型 `systemSmall` 小组件（本 App 无 CarPlay 集成，点击不打开 App）；Widget 依赖 App Group（自签若不支持则小组件无数据，Live Activity 不受影响）；LX04 是否显示 iOS 26 CarPlay 组件需实测 |

## v1.2 更新（参考主流 iPhone OBD / 速度计 App 重构）

| 模块 | 说明 |
|---|---|
| 视觉风格 | 深色驾驶舱 + 保留 iOS 27 Liquid Glass 质感；设计令牌 `DesignSystem.swift`；每个指标固定语义色；圆角等宽大数字；系统字体 |
| 仪表页 | 顶部连接条（点击打开连接页：附近 BLE 设备列表 / 手动连接）；**可滑动仪表盘分页**（仪表 / 性能 / 数据 3 页，页面标签切换）；编辑模式增删/缩放/预设；点按指针表进入**全屏大表盘**（上下滑切换指标） |
| 横屏支持 | 全 App 支持横屏（竖屏 + 左/右横屏）；仪表页横屏自动进入**全屏驾驶舱**（隐藏 Tab 栏，大车速表 + 转速表 + 关键数据）；行程页横屏为左地图右统计；其他页自动多列 |
| 地图 | 新增**定位按钮**（正在记录 → 跟随车辆位置；回放 → 跟随回放位置；拖动/缩放地图自动退出跟随）；地图样式切换（标准 / 混合卫星）；**全屏地图**；实时位置蓝点；减少动态效果时关闭地图动画 |
| 行程自动记录 | 新状态机：**点火自动开始**（转速 ≥ 500 或 车速 ≥ 3 或 电压 ≥ 13.3V 持续 2s）→ 记录中 → **熄火后等待设定时间自动结束保存**（默认 3 分钟，可设 30 秒/1/3/5 分钟）；**停车不结束**；**BLE 异常断开自动重连并接续同一行程**；手动断开保存；App 被杀后快照恢复（`activeTrip.json`）；熄火 5 分钟自动断开 BLE |
| 性能测试 | 新增性能测试页（仪表右上角秒表 / 行程页“性能测试”）：**0-100 km/h 加速**（最佳/上次、实时计时）与 **100-0 km/h 刹车距离**（加速到 100 以上 → 全力制动 → 距离/时间，最佳/上次）；测试时只高频轮询车速 PID；结果持久化，可清除 |
| 诊断增强 | 故障码**中文通俗解释**（内置常见码表 + 分类兜底）；**就绪状态 I/M**（Mode 01 PID 01，MIL/监测项）；**冻结帧**（Mode 02）；清除故障码仍二次确认 |
| 数据页 | 分类瓦片增加**迷你趋势线**（最近 60 个采样点）；横屏 4 列 |
| 导出 | 行程轨迹导出 **GPX** 与 **CSV**（系统分享）；日志导出保留 |
| HUD | 全屏 HUD 镜像模式（左右镜像大号车速 + 转速/水温/电压，熄屏常亮，点击“退出”返回） |
| 设置 | 外观（深色/浅色/跟随系统）、熄火自动结束等待、断线自动重连、地图样式、性能成绩管理、单位/阈值/油价/定位权限等 |
| 设计规范 | 遵循 Apple HIG 与 `apple-design` 技能（系统字体与层级、44pt 点击区域、触觉反馈仅在关键节点、减少动态效果、无障碍标签、破坏性操作确认） |

**与 LX04 原型的差异**
- 去掉「悬浮仪表」（iOS 不允许跨 App 悬浮窗）；报警改为 App 内横幅 + 系统提示音 + 振动。
- 地图由 OpenFreeMap/MapLibre 换成 **MapKit**（系统自带、国内高德数据、零依赖）；深色模式自动切暗色地图。
- 定位直接使用 **iPhone GPS（CoreLocation）**，不需要模拟数据；无 GPS 权限时轨迹为空并提示。
- 新增 BLE OBD 真实连接（CoreBluetooth），协议解析与 Android 版 `PidParser` 一致。

**界面风格（iPhone 17 Pro / iOS 27）**
- 采用 iOS 26 起的 **Liquid Glass** 设计语言：全屏深色渐变 + 柔光晕背景，内容卡片用原生 `glassEffect` 玻璃卡片，
  按钮用 `.buttonStyle(.glass / .glassProminent)`，地图上的徽标/回放条用玻璃胶囊，系统 TabView 自动是 iOS 26 的悬浮玻璃标签栏。
- 玻璃 API 需要 **Xcode 26+（Swift 6.2+ / iOS 26 SDK）** 编译，workflow 里已自动选择最新稳定 Xcode；
  用旧 Xcode 构建时会自动退化为毛玻璃材质（代码里用 `#if compiler(>=6.2)` 做了编译期回退），功能不受影响。

## 目录结构

```
obdios/
├─ project.yml                  # XcodeGen 工程描述（自动生成 .xcodeproj / Info.plist；支持横屏）
├─ .github/workflows/ios.yml    # GitHub Actions：macOS 云构建 → 未签名 IPA
├─ docs/P3-design.md            # P3 设计稿（自定义 PID / 主题皮肤 / iCloud / 小组件等）
├─ docs/v1.3-design.md          # v1.3 设计稿（合并原 v1.3 + v1.4：数据/安全/HIG/Live Activity/Widget/CarPlay/Siri 等）
├─ LXObdWidget/                 # WidgetKit 扩展：主屏/锁屏/StandBy/CarPlay 小组件 + Live Activity
├─ LXObd/Shared/                # App 与 Widget 共享：WidgetState、TripActivityAttributes
├─ LXObd/DataLogger.swift       # 数据记录 CSV + 电压历史
├─ LXObd/CustomPid.swift        # 自定义 PID 读取/解析
├─ LXObd/TripLiveActivityManager.swift / WidgetSync.swift / TripGeocoder.swift / AppIntents.swift
├─ LXObd/Assets.xcassets        # App 图标
├─ LXObd/
│  ├─ LXObdApp.swift            # App 入口 / 环境对象注入
│  ├─ Models.swift              # Trip / TripPoint / FuelRecord / LiveData / DashboardPage / TripPhase 等
│  ├─ PidParser.swift           # ELM327 解析 + OBD PID 公式 + 就绪状态/冻结帧解析
│  ├─ BleManager.swift          # CoreBluetooth：设备列表扫描 / 自动连接 / 手动连接
│  ├─ LocationManager.swift     # CoreLocation：GPS 轨迹点（含速度）+ 当前定位
│  ├─ ObdStore.swift            # 连接/轮询/衍生计算/性能测试/报警/DTC/就绪/冻结帧/趋势
│  ├─ TripRecorder.swift        # 行程自动状态机（点火开始 / 熄火结束 / 快照恢复）
│  ├─ TripStore.swift           # 历史行程 + 加油记录 + 进行中行程快照
│  ├─ SettingsStore.swift       # 设置（UserDefaults，兼容 v1.1 迁移）
│  ├─ Metrics.swift             # 格式化 / 表盘规格 / 组件目录 / 3 页默认仪表盘
│  ├─ DesignSystem.swift        # 设计令牌 / 语义色 / Sparkline / GlassIconButton
│  ├─ Theme.swift               # 轨迹速度色标
│  ├─ DtcDescriptions.swift     # 常见故障码中文解释
│  ├─ Export.swift              # GPX / CSV 导出
│  └─ Views/
│     ├─ RootView.swift         # TabView（仪表/行程/油耗/数据/诊断）
│     ├─ DashboardView.swift    # 分页仪表盘 + 横屏驾驶舱 + 编辑 + 添加组件
│     ├─ BigGaugeView.swift     # 单一全屏大表盘
│     ├─ ConnectionSheet.swift  # 连接页（设备列表）
│     ├─ PerformanceView.swift  # 0-100 加速 / 100-0 刹车距离
│     ├─ HUDView.swift          # HUD 镜像模式
│     ├─ Widgets.swift          # DialGaugeView（Canvas 指针表）/ TileView
│     ├─ TripView.swift         # 行程+轨迹页（定位/跟随/全屏地图/回放/导出/横屏）
│     ├─ TripMapView.swift      # MKMapView 封装 + 速度着色 MKOverlayRenderer + 跟随/拖动检测
│     ├─ FuelView.swift         # 油耗 + 加油记账 + Charts
│     ├─ DataView.swift         # 数据分类 + 趋势线
│     ├─ DiagView.swift         # 诊断（故障码解释 / 就绪状态 / 冻结帧 / VIN / 日志）
│     ├─ SettingsView.swift     # 设置
│     └─ Glass.swift            # Liquid Glass 卡片/按钮 + 背景
```

## 怎么构建 IPA（当前没有 Mac 也能做）

> 构建 iOS 安装包必须有 macOS + Xcode。最省事的办法是让 **GitHub Actions 的 macOS 云机器**帮你编译，产出**未签名 IPA**，再用手机上的 **baristore** 自签安装（免费 Apple ID 证书 7 天有效，到期重签即可；同一 Bundle ID 重签一般保留 App 数据）。

### A. GitHub Actions 云构建（推荐）

1. 仓库：`https://github.com/KuaileSheng/lxobd-ios`（公开）；workflow 使用 `macos-15-intel`（arm64 runner 排队较长）。
2. 推送 `main` 后自动运行 `iOS Build (unsigned IPA)`；也可在仓库 **Actions → iOS Build (unsigned IPA) → Run workflow** 手动触发。
3. 运行完成后在该次运行的 **Artifacts** 里下载 `LXObd-unsigned-ipa`（zip），解压得到 `LXObd-unsigned.ipa`。
4. 把 IPA 传到 iPhone，用 **baristore** 导入 → 选择证书自签 → 安装。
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

1. 把 **iCar Pro 2S** 插到 508 的 OBD 口，打开手机蓝牙；App 启动会自动扫描（名称含 `IOS-VLINK` / `Vgate` / `iCar` 等）并连接，也可点主页“连接 OBD”打开连接页从附近设备列表手动选择。
2. 连接成功后自动执行 `ATZ / ATE0 / ATL0 / ATS0 / ATH0 / ATSP0 / ATDPN`（期望 `A6` = ISO 15765-4 CAN 11/500），探测支持的 PID，然后开始轮询。
3. **定位**：首次会弹「使用期间」授权；要锁屏/后台继续记录轨迹，请到 设置 → 定位与轨迹 → 申请「始终」定位，并在系统设置里允许「始终」+ 精确位置。
4. **行程自动记录**：连接后待命；检测到点火/移动自动开始；停车（发动机运转）不会结束；**熄火**后等待设定时间（默认 3 分钟）自动结束并保存行程；BLE 意外断开会自动重连并继续同一行程；手动“断开”会保存当前行程。熄火 5 分钟后自动断开 BLE。
5. 行程页：地图右下角 **定位按钮** 跟随车辆/回放位置（拖动地图自动退出跟随）；可切换地图样式、全屏地图、回放、导出 GPX/CSV、进入性能测试。
6. 性能测试：0-100 km/h 加速 / 100-0 km/h 刹车距离；请确保安全条件下测试。
7. 仪表页点按任意指针表进入全屏大表盘；横屏自动进入驾驶舱；右上角可开 HUD 镜像模式。
8. 诊断页可读故障码（带中文解释）、就绪状态、冻结帧、VIN、导出日志；清除故障码前会二次确认。

## 已知限制 / 注意

- 免费自签证书 7 天过期，到期用 baristore 重签同一 Bundle ID 覆盖安装（数据一般保留）。
- iOS 后台限制：App 切到后台/锁屏后，BLE 轮询（bluetooth-central）与定位（location）可短时间继续，但长时间后台可能被系统挂起——**建议驾驶时保持 App 在前台**；轨迹记录在授权「始终」定位后可后台继续。
- 地图依赖 Apple 地图数据，需联网加载瓦片（无离线地图）。
- 油耗按 OBD 的燃油消耗率（PID 5E）或空气流量估算；实车是否支持 5E 取决于 ECU，不支持时自动用 MAF 公式回退。
- 性能测试数据来自 OBD 车速轮询（约 0.1–0.3 秒一次），与专业 GPS 设备存在误差。
- 尚未实现：自定义 PID、主题皮肤、iCloud 同步、桌面小组件（见 `docs/P3-design.md` 设计稿）。
