# SodaGlass

汽水音乐 22.0.0 的实验性 iOS 26/27 界面增强插件。

首版只识别 UIKit 标准 UITabBar，使用系统 UIGlassEffect（运行时检测），不修改播放、账号、支付或网络逻辑。不会猜测私有类名；自绘底栏不受支持。默认开启，NSUserDefaults 键 SodaGlass.enabled 为 false 时恢复原样；尚无设置界面。没有真机验证，不保证 22.0.0 实际采用 UITabBar。

## 构建
GitHub Actions 在 main 提交后构建 rootless deb 与 dylib。编译通过不代表宿主适配成功。

## 测试
在合法授权的测试环境验证底栏显示、点击、页面切换、横竖屏、深浅色及关闭恢复。若未识别底栏，保持原界面。

MIT 许可证。
