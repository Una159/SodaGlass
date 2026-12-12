# SodaGlass 更新日志

## 1.0.25 — 工程化维护体系完善

### 新增
- 控制中心重构为正式运行控制台，加入运行状态、组件统计、配置导出/导入、分级重置和参数数值反馈。
- 新增项目生命周期文档：当前产品化、中期稳定适配、长期可维护架构、后期维护与发布门槛。
- 新增兼容矩阵与验证等级：Build verified / Structure verified / Runtime verified / Stable。
- 新增贡献规范、Security/Privacy 说明、Bug 模板、兼容性报告模板。
- README 增加维护策略、开源地址和项目治理入口。

### 维护原则
- 编译成功不等于运行时兼容。
- 新宿主版本必须经过结构验证和真机回归后才能标记支持。
- 结构不满足时优先回退宿主原生表现，不猜测控件或事件。
- 兼容性、崩溃、布局回归和性能问题优先于新增功能。


## 1.0.25 — 架构重构进行中

### 已完成
- 建立 `Core / Settings / Native / Features / Diagnostics / App` 模块边界，并补充 `ARCHITECTURE.md`。
- 新增 `SGCore` 公共配置基础层，统一插件版本、偏好键和基础读取接口。
- 新增独立 `SGDiagnostics` 模块，设置中心的组件诊断页面与复制入口不再直接依赖调试实现。
- 将 SchubertAppStore 22.0.0 已确认的二进制组件索引及组件角色识别迁入 Diagnostics。
- 将运行时组件扫描、节点描述、层级路径、控件 target/action 状态及诊断快照迁入 Diagnostics。
- Diagnostics 通过只读运行时接口获取可见性、ESTabBar 识别、当前选中项和 Glass 状态，避免反向依赖 Hook 层。
- 保留原有配置键、双指长按设置入口、ESTabBar 原始事件链及现有 Liquid Glass 行为。
- 修复诊断设置页前置声明问题，并清理迁移后遗留的旧诊断包装声明/实现。
- Diagnostics 第一阶段重构已通过 GitHub Actions Build #83；二进制索引迁移已通过 Build #86。
- 运行时组件扫描、节点/路径/控件状态与诊断快照已完成模块迁移，并通过 GitHub Actions Build #91。
- 已彻底移除旧 Deep Picker、点选报告、候选点扫描及 Reports 遗留路径；正式诊断入口统一保留在设置中心，并通过 GitHub Actions Build #93。
- 新增 `SodaGlass.modulesEnabled` 真正的页面组件全局开关，并保留各页面模块独立开关；已通过 GitHub Actions Build #96。
- `SGSettingsController` 已迁入独立 `Sources/Settings` 模块，通过窄运行时接口与宿主刷新/Tab 状态解耦；已通过 GitHub Actions Build #101。

### 进行中
- 后续拆分 ESTabBar / Native hooks，继续以汽水音乐 22.0.0 解密二进制确认的原始组件为依据。

### 验证状态
- 目标应用：汽水音乐 22.0.0。
- 分支：仅 `main`。
- 已完成项均已提交源码；编译状态按对应 GitHub Actions 记录标注。
- 最新迁移仍需 Actions 编译验证及 iPhone 真机验证；未将编译成功等同于运行时验证。
