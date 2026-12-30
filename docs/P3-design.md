# LX OBD P3 设计稿（暂不实现，仅设计）

> 版本：2026-12-30 · 对应 iOS 1.2 之后的下一阶段规划
> 原则：P3 只做「能明显提升日常使用价值且不破坏现有简洁结构」的功能；所有新增入口放在二级页面，不增加主 Tab 数量。

---

## 1. 自定义 PID（Custom PIDs）

### 目标
支持车主添加非标准 OBD 参数（如变速箱油温、电池 SOC、DPF 温度、增压压力等），并像内置指标一样用于仪表盘、数据页、报警和趋势图。

### 数据模型
```swift
struct CustomPid: Codable, Identifiable {
    var id: String            // "user:<uuid>"
    var name: String          // 显示名：如“变速箱油温”
    var shortName: String     // 仪表标签：如“油温”
    var mode: String          // "01" / "22"（UDS）
    var pid: String           // "0C" 或 "F40D"
    var header: String?       // 可选：ATSH 指定的 ECU 地址（如 "7E1"）
    var byteIndex: Int        // 数据起始字节
    var byteCount: Int        // 1/2/4
    var signed: Bool          // 有符号整数
    var scale: Double         // a
    var offset: Double        // b
    var unit: String          // "°C" / "bar" / "%"
    var minValue: Double
    var maxValue: Double
    var redZoneHigh: Double?
    var icon: String          // SF Symbol
    var enabled: Bool
}
```
公式：`value = (raw * scale) + offset`（raw 按字节序大端解析，支持 signed）。

### 解析与轮询
- `PidParser` 增加 `applyCustom(pid:data:to:)`，复用 `hexBytes`/`bytesAfter`；Mode 22 响应前缀 `62 PID ...`。
- `ObdStore.supportedPids` 探测逻辑不改变内置 PID；自定义 PID 在连接后逐个试读一次，成功的加入轮询列表（失败标记不可用，不阻塞主循环）。
- 轮询优先级：安全相关（水温/电压/转速/车速）优先；自定义 PID 放在每个周期末尾或降频（每 3 个周期读一次）。

### UI
- 设置 → 自定义 PID → 列表（开关、编辑、删除、测试读取）。
- 新增/编辑页：名称、模式、PID、字节位置/长度、公式 a/b、单位、量程、红区、图标；底部“测试读取”实时显示原始字节与计算结果。
- 仪表盘“添加组件”出现自定义 PID 的数字格/指针表（与内置组件统一 `WidgetCatalog` 动态生成）。
- 报警：设置页“自定义报警”可对自定义 PID 设置上下限。

### 风险与限制
- 不同车型 ECU 地址/协议差异大，需要用户自行查资料；提供“常见车型预设库”作为后续可选下载（JSON）。
- 错误 PID 可能导致 ELM327 超时：统一超时 1.2s，连续失败 3 次自动禁用并提示。

---

## 2. 主题皮肤（Themes）

### 目标
在现有深色/浅色/跟随系统基础上，提供 3–4 套驾驶舱配色皮肤，并允许用户选择仪表指针样式。

### 设计
- `Theme` 结构（Codable）：背景渐变色、玻璃 tint、主强调色、语义色表（车速/转速/水温/电压/燃油/增压/G）、仪表弧线宽度、指针形状（细针/粗针/数字弧）。
- 内置皮肤：
  1. **Neon Green（默认）**：现有深色驾驶舱
  2. **Ice Blue**：冷蓝仪表 + 青色强调
  3. **Amber Classic**：琥珀色指针 + 暖黑背景（复古仪表）
  4. **Daylight**：浅色高对比（白天强光）
- 实现方式：`DesignSystem.DS` 由静态常量改为 `ThemeManager.current`（@EnvironmentObject），所有视图用 `DS.accent` 等动态读取；`ThemeManager` 持久化到 Settings。
- 设置 → 外观 → 皮肤选择（预览小卡片）。
- 自定义入口（P3.5）：用户可调主强调色/背景亮度，导出/导入主题 JSON。

### 风险
- 需要逐屏替换静态颜色引用，改动面较大；分两步：先做内置皮肤切换，再开放自定义。

---

## 3. iCloud 备份与同步

### 目标
换机 / 重装后恢复行程、加油记录、设置、自定义 PID 与主题；多设备（iPhone/iPad）同步。

### 方案
- 使用 **CloudKit 私有数据库**（免费额度足够个人使用），容器 `iCloud.com.lx04.obd`。
- 记录类型：`TripRecord`（含轨迹点压缩 JSON，>100KB 时拆分为 `TripChunk`）、`FuelRecord`、`SettingsRecord`、`ThemeRecord`。
- 同步策略：本地 JSON 仍是唯一真相源；变更后写 CloudKit；启动/前台时增量拉取合并（按 UUID + updatedAt 冲突解决：后写胜出）。
- 轨迹点压缩：把 `TripPoint` 序列化为紧凑数组 `[[lat,lon,v,t]]` + gzip（`NSData.compressed`），降低 CloudKit 记录体积。
- 设置页新增“iCloud 同步”开关与“上次同步时间 / 立即同步”；未登录 iCloud 或关闭时完全本地运行。

### 风险
- 需要 Apple Developer 账号开启 iCloud 能力与容器（自签证书场景需注意权限；免费 Apple ID 自签可能不支持 CloudKit 能力，届时提供“文件备份/恢复”降级方案：导出 zip 到 iCloud Drive/Files）。

---

## 4. 主屏 / 锁屏小组件与灵动岛

### 目标
不打开 App 也能看最近行程油耗、本次里程、故障码数量；记录中在灵动岛显示行程状态。

### 方案
- 新增 Widget Extension（`WidgetKit`）：
  - 主屏小号：最近一次行程油耗 + 里程
  - 主屏中号：本月里程 / 油费 / 平均油耗
  - 锁屏圆形/矩形：本次行程状态（记录中/待命）+ 电压
- 共享数据：主 App 与 Widget 通过 **App Group**（`group.com.lx04.obd`）共享 `trips.json` / 简版 `widget-state.json`（每次 tickDerived 限频写 5 秒一次）。
- 灵动岛 / Live Activity（ActivityKit）：记录中显示“行程中 · 里程 · 时长”，锁屏显示本次行程；需 iOS 16.1+。
- 风险：自签安装对 Widget/App Group 的支持有限，需在 Baristore 实际验证；若不支持，仅保留 App 内功能。

---

## 5. 其他候选（P3.5+）

- **Siri 快捷指令 / App Intents**：读故障码、开始/结束行程、查询油耗。
- **Apple Watch 伴侣**：显示车速/转速，表冠切换页面（需要独立 Watch target，自签复杂，优先级低）。
- **本地通知**：水温高/超速等报警在后台时推送通知（需通知权限；已有前台声音/震动）。
- **数据记录（Data Logging）**：长时间记录全部 PID 到 CSV，支持导出与回放。
- **路线/地点自动命名**：用 CLGeocoder 给行程起止点反查地名（如“家 → 公司”）。
- **胎压（TPMS）**：需车辆支持 Mode 22 厂商 PID 或直接读标准 PID（部分车型）。
- **OBD 连接向导**：首次使用分步引导（插适配器 → 开蓝牙 → 授权 → 选设备 → 点火测试）。

---

## 6. 里程碑建议

| 阶段 | 内容 | 预估 |
|---|---|---|
| P3.1 | 主题皮肤（内置 4 套）+ 设置切换 | 1 轮迭代 |
| P3.2 | 自定义 PID（含测试读取、仪表盘接入） | 2 轮迭代 |
| P3.3 | 文件备份/恢复（导出 zip 到 Files）+ 可选 CloudKit | 1–2 轮迭代 |
| P3.4 | Widget Extension + Live Activity（需验证自签支持） | 2 轮迭代 |
| P3.5 | Siri 快捷指令、数据日志、地点命名 | 按需 |

## 7. 兼容性约束

- 最低 iOS 16.0 保持不变；Liquid Glass API 继续用 `#if compiler(>=6.2)` + `@available(iOS 26.0, *)` 保护。
- 所有 P3 功能默认关闭或藏在二级页面，不改变现有 5 Tab 结构与主流程。
- 旧版本 `lxobd.settings.v1` 存档必须可平滑升级（新增字段用可选/默认值解码）。
