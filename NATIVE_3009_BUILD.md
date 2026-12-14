# VeneraX 3.0.0+3009 源码交付

## 编译

要求：Mac、Xcode 26 或更新版本、Flutter 3.44.3（Dart 3.12+）、Python 3、Git、zip。最低运行系统仍为 iOS 15.1。Bundle ID、App Group 和数据路径沿用原工程。

```bash
# 先确认当前选择的 Xcode 自带 iOS 26+ SDK
xcrun --sdk iphoneos --show-sdk-version
flutter --version
bash tool/build_ios_local.sh
```

输出：`out/VeneraX-ios-3.0.0+3009.ipa`、`out/SHA256.txt`。脚本输出未签名 IPA，需要自行签名安装。首次构建会下载 Flutter、SPM 及 ONNX 依赖。

手动构建等价步骤：

```bash
flutter pub get
python3 tool/fix_onnx_spm.py
flutter config --enable-swift-package-manager
CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
  flutter build ios --release --no-codesign
```

保留 `tool/fix_onnx_spm.py`：它解决原工程 ONNX 失效下载域名，保留完整 Objective-C 绑定，不是删掉 ONNX 功能。

GitHub Actions 入口仍为 `.github/workflows/ipa-only.yml`，推送 `build/ipa-only` 只跑 IPA。附加测试仍可通过 `workflow_dispatch` 手动运行。此包无需 GH_TOKEN 即可在 Mac 构建。

## 本轮改动

- 基于实际安装反馈的 **3008 / 7301697f** 修改，不回退到旧版 UI。
- 首页源内容：切源、推荐、星期、分区换一换、查看更多、搜索和编辑按钮放入同一个 SwiftUI 滚动容器。原数据请求、缓存、分区种子仍由 Dart 负责；四列封面继续沿用宿主图片加载。
- 保留自定义首页分区的已保存顺序、显隐、管理入口和首页编辑路径。源分区隐藏时不会继续显示其源切换控件。
- 详情页主要动作改为固定的原生玻璃操作区：阅读、继续、从头开始、点赞、收藏、稍后阅读、定位、评论、翻译、描述展开和回顶。收藏快捷长按与翻译长按保留；过多操作在同一个原生操作容器内滚动，不被 Flutter 列表裁切。
- 目录主体仍用原来的索引、排序、日期、封面、多选、已读状态逻辑。目录工具从底部原生“章节”菜单进入，避免在滚动标题里嵌入原生按钮。阅读器正文与手势逻辑未重写。
- 共用选择、设置选项、漫画源选项、日期来源、评论来源、评论排序、书架/文件夹/本机排序、合集排序、章节排序、图片收藏复合筛选接入共用原生面板。
- 排序面板的临时选择只有“确认”才保存；取消和下滑关闭不写入。应用到全部文件夹保留原保存范围。
- 分类选中项不再继承浅蓝背景配白字：使用局部深蓝填充、白色文字、勾选标记；普通选项使用系统主文字色，页面底色继续跟随 App，不把背景做成玻璃。
- 新增 `ios/Runner/NativeChoices.swift`，已加入 Runner 编译目标。

## 检查边界

已做：改动 Dart/Swift 文件的 Tree-sitter 语法分析（无 ERROR 节点）、`git diff --check`、新增 JavaScript 工具语法检查、Xcode 源文件注册检查、源码归档完整性检查。

**尚未做：3009 的 Xcode 编译、Flutter 分析器完整类型检查、模拟器/真机交互与渲染验收。** 这次按要求交源码由你打包，不声称这些验证已经通过。Tree-sitter 语法检查不是 Xcode 编译。

此工程仍为 Flutter + SwiftUI/UIKit 混合架构。漫画正文、目录内容、复杂业务表单等并非全 App 100% SwiftUI 原生重写；本次重点是移除跨层贴材质方式、统一上述页面操作与选择面板。其他复杂表单保留原业务界面与逻辑，避免以删除功能换视觉统一。

## 文件

- `ios/Runner/NativeCatalog.swift`：原生分类/首页/来源库及固定操作区。
- `ios/Runner/NativeGlass.swift`：UIKit 控件和长按动作面板。
- `ios/Runner/NativeChoices.swift`：共用单选、排序与复合筛选。
- `lib/components/native_catalog.dart`：数据快照、封面与命令桥接。
- `lib/components/native_glass.dart`：原生动作模型与选择 API。
- 同目录 `CHANGES_3009.patch`：相对 3008 的完整本地差异（包含新增文件）。

归档不含 `.git`、本机环境变量、账号凭据、签名材料、Flutter 构建缓存或以前的 IPA。
