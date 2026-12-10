# SodaGlass

汽水音乐原生液态玻璃界面改造插件（实验版）。当前 **0.5.0**，目标汽水音乐 22.0.0、iOS 26+。支持通过主分支 Actions 构建独立 dylib 和 rootless DEB。编译成功不代表真机验收通过。

## 0.4.3 — 稳定性修复

- 基于真机曾成功显示底栏的 0.4.1，移除 0.4.2 的系统媒体信息 setter hook、中心图标实时同步与媒体更新回调。
- 暂停实验性悬浮歌曲卡片，忽略原有开启偏好。
- 原生代理仅在首次进入、宿主标签重绑定或几何改变时强制布局并做五项校验；稳定布局时不再重复强制布局、设置 enabled 或隐藏玻璃。保留定时可见性检测和恢复宿主按钮。
- 卡死根因尚未由真机堆栈证实；本版是针对可疑路径的回退与减负，不代表已经解决所有问题。中央播放状态动态同步、内容延伸之后再单独验证。

## 0.4.2 — 播放状态及歌曲信息

- 录屏确认 0.4.1 原生底栏已可显示和切页；但中央显示固定音符，视频广告元数据误入歌曲卡片。
- 中央选中标签根据系统提供的播放速率呈现播放/暂停符号，非音乐页只有明确音频元数据才显示封面。操作仍交给原宿主控件。
- 歌曲卡片仅在发现和我的页面显示，要求明确音频媒体类型、歌曲标题、歌手、有效时长；拒绝视频、未知类型及直播信息。没有足够字段时自动隐藏，无法保证宿主错误标注的音频一定能排除。
- 元数据更新即时刷新，同时保留定时校验。未改变播放器接口、广告播放或账号权益。仍需要真机验证中央重复点击行为、元数据可用性和内容延伸效果；本版未调整滚动内容布局。

## 0.4.1 — 防止底栏消失

- 真机报告确认 0.4.0 曾通过代理初始化但整条底栏不可见。现在系统代理改为宿主底栏的同级视图；在屏幕内、有五个可见标签、五个触摸探测点均命中代理时才隐藏原控件。
- 检查失败立即恢复原控件，保留此前玻璃兼容路径，并记录失败原因。前台监测会撤销失去可见性或交互的代理；不发送模拟触摸。
- 上述检查是运行时结构验证，并非真机渲染截图。仍待重新注入测试。

## 0.4.0

- 独立设置中心：双指长按约 0.8 秒 → 插件设置中心。总开关、原生悬浮底栏开关、实验性悬浮歌曲卡片、兼容性报告、恢复默认。旧点选诊断仍保留。
- 原生底栏：延续 0.3.0 的 UIKit UITabBar 展示层，只在 22.0.0 的原始五个按钮及其公开 UIControl 事件完整匹配时启用，点击交回宿主。新增具体回退原因（版本、标签数量、选中状态、事件、布局），不匹配则使用旧玻璃兼容路径。
- 悬浮歌曲卡片：默认关闭，独立开关。仅在原生代理激活、非音乐页、窗口处于前台、无模态、存在公开 Now Playing 歌曲信息且有容纳空间时显示。显示歌曲标题、歌手、封面；点击调用原音乐标签事件，不额外实现播放/暂停、后台控制或调用私有播放器 API。歌曲信息不保存也不上传。布局空间只确保卡片在父视图内，不保证底层列表不会被覆盖，因此仍需真机调试。
- 禁用时撤掉插件展示层并恢复宿主；不更改账户、会员、广告、权限、网络或音频逻辑。未复用 GPL 第三方代码，仍为 MIT。

## 真机验收（尚未完成）

1. 发现、听抖音、音乐、福利、我的五个页面分别截图，判断是否为系统底栏。
2. 连续切换标签、点击中央播放按钮、后台切回、打开/关闭弹窗，确认功能与原版一致。
3. 如果底栏回退，双指长按 → 插件设置中心 → 复制兼容性报告；点选报告另包含 UIControl 事件掩码，不收集账户信息。
4. 开启悬浮歌曲卡片，在发现页播放歌曲，检查标题、封面更新、点击是否返回音乐页，以及是否遮挡内容；失败直接关闭。
5. 在设置关闭插件后确认恢复原版。当前未实现内容延伸、自动缩栏、播放/暂停新控件或播放器完整重构。

## 构建

Actions 构建 rootless DEB、arm64 dylib，并生成 SHA256SUMS。清单含 dist/ 前缀，从 dist 父目录执行 `shasum -a 256 -c dist/SHA256SUMS`。

MIT 许可证。

## 0.4.4
- 合并底栏布局事件，避免布局期间修改视图树；保留原生交互及回退。尚待真机验证。

## 0.5.0
默认保留宿主五项交互，使用系统玻璃及动态选中胶囊。实验替换模式可选，待真机验证。

## 0.5.1
双指长按 → 开始自动诊断 → 逐页停留约3秒 → 复制底栏诊断日志。只记录视图类名、布局与材质状态，不改变外观逻辑。

## 1.0.0 — Global theme engine (device validation pending)
- Independent tab, navigation, search, playback, card, menu, list and settings switches; global material, radius and opacity settings.
- Runtime classification of visible UIKit / named host components; exact coverage depends on host hierarchy. No Mach-O rewriting, account, audio or subscription changes.
- Central UIGlassEffect with blur fallback; reversible appearance changes; bounded scans, no global UIView layout hook.
- Two-finger long press → 复制实际生效日志: per-module requested/matched/applied/material/suspectCovered/deferred counts and tab hierarchy. Material attachment is not a pixel-level success guarantee. Automatic multi-page snapshots remain available.
- Original bottom bar interactions are preserved by default. Experimental proxy remains opt-in.

Native UINavigationBar uses a type-safe UIBlurEffect appearance fallback; diagnostics distinguish attached UIGlassEffect panes from blur. Custom navigation containers may use UIGlassEffect.

## 1.0.1
Default compatible floating blur material (existing explicit preferences retained); inset glass panes and subtle rim. Native glass remains selectable. Native navigation bar appearance continues to use the supported blur API. Device validation pending.
