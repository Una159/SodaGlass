# SodaGlass

汽水音乐的实验性 iOS 底栏玻璃化插件。当前为 **0.3.0**，项目以汽水音乐 22.0.0 为适配目标，未完成全页面真机验证。

## 已实现

- 0.3.0：全新的原生 UIKit `UITabBar` 展示层，系统负责玻璃、选中效果及布局；仅当汽水 22.0.0 的五个原始控件及触发事件全部匹配时启用，点击转交宿主原控件。否则保留 0.2.2 兼容路径。尚未验证真机切换、中央播放/暂停和背景滚动覆盖。未复制第三方代码，也未修改许可证。

- 0.2.2 根据汽水音乐 22.0.0 Mach-O 的 Swift 字段与 Objective-C ivar 元数据，直接定位 ESTabBar 的 backgroundView、backgroundImageView、backgroundEffectView、shadowImageView 和 contentView；只处理已识别的装饰背景，玻璃置于原始内容与按钮之后，关闭时恢复宿主状态。字段未匹配时沿用兼容路径。真机效果仍待验收。

- 支持标准 UIKit 底栏，以及符合尺寸、位置判定的汽水自绘底栏；未识别到目标时保留原样。
- 在目标应用内双指长按约 0.8 秒可打开 SodaGlass 调试菜单，调整边距、底部留白、圆角和不透明度，可关闭玻璃并恢复默认。
- 点选报告记录组件类名、坐标和子视图数量。可分别记录一个生效页面和一个不生效页面，并从调试菜单复制全部报告。
- **当前没有去广告、去推广弹窗或迷你播放器增强功能。** 不修改播放、登录、付费、权限或网络逻辑。

## 构建与校验

GitHub Actions 为主分支构建 rootless DEB 和独立 arm64 动态库。构建成功不代表真机验证通过。当前 ZIP 内的 `SHA256SUMS` 使用构建目录 `dist/` 前缀；校验时把解压的文件放在同一 `dist/` 目录下，并从其父目录执行 `shasum -a 256 -c dist/SHA256SUMS`。

## 下一步

1. 先用生效和未生效页面的点选报告比对底栏，避免把普通视图误识别为底栏。
2. 推广处理从一个可关闭、已确认的推广弹窗开始，单独开关、默认关闭、不匹配就保持原样。不按通用弹窗类型批量隐藏；登录、支付、权限提示和播放错误必须保留。
3. 参考 [AMapNoAds](https://github.com/Una159/AMapNoAds#readme) 的点选诊断与撤销设计，不复用高德的宿主类。参考 [Loon 规则目录](https://github.com/LitchiCherry/LoonTool) 和 [GKD 汽水音乐规则目录](https://github.com/jjyy333/gkdbycustom/blob/main/docs/com.luna.music.md) 的推广场景分类；它们不是可直接用于本 iOS 插件的实现。

MIT 许可证。
