# myTvFilePlayer (iOS)

局域网 DLNA 媒体浏览器 + 播放器。**iPhone / iPad，最低 iOS 12.0**（iOS 12.5.8 实测目标机）。

这是 Android 版 [`myTvFilePlayer`](../myTvFilePlayer)（乐视 X4-40C 上用的那个）的 iOS 移植，
功能一一对应：SSDP 发现 → 服务器选择 → 目录浏览（自然排序、分页）→ 播放 / 切集 / 断点续播。

**零三方依赖**：没有 CocoaPods、没有 SPM、没有 SwiftUI。只有 UIKit + AVFoundation + Foundation。

---

## 一、安装（ipa 是未签名的）

GitHub Actions 只能产出**未签名** ipa（没有你的证书无法签名）。iOS 12.5.8 上装它有两条路：

| 方式 | 需要 | 有效期 | 说明 |
|---|---|---|---|
| **Sideloadly / AltStore** | Windows 或 macOS + 你的 Apple ID（免费即可） | 7 天，到期重签 | 手机连电脑，把 ipa 拖进去，输入 Apple ID 和专用密码；首次装完要在「设置 → 通用 → 设备管理」里信任开发者 |
| **越狱 + AppSync Unified** | 已越狱（iOS 12.5.8 可用 checkra1n） | 永久 | Cydia/Sileo 装 AppSync Unified，直接安装 ipa，不用签名 |

下载地址：仓库 **Actions** 页最近一次成功构建的 `myTvFilePlayer-unsigned-ipa` 工件，
或打 tag 后 **Releases** 里的附件。

---

## 二、手势

原 Android 版是遥控器操作，iOS 换成手势：

| 操作 | 作用 |
|---|---|
| 点按卡片 | 进目录 / 播放 |
| 上滑 | 下一集 |
| 下滑 | 上一集 |
| 右滑 | +30 秒 |
| 左滑 | −30 秒 |
| 单击画面 | 显示 / 隐藏控制条 |
| 双击画面 | 暂停 / 继续 |
| 右上 ☰ | 播放列表（点任一项切换） |
| 顶部 ✕ | 退出播放，记住断点 |

断点续播规则与 Android 版一致：看过 15 秒以上、离结尾还有 30 秒以上才记；看完自动清除。

---

## 三、构建

### 远程（不需要 Mac）

推到 `main` 或手动 `workflow_dispatch` 即触发 `.github/workflows/ios.yml`：

```
xcodegen generate
xcodebuild -scheme myTvFilePlayer -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO
→ Payload/myTvFilePlayer.app → zip → out/myTvFilePlayer-unsigned.ipa
```

workflow 会校验产物的 `minos` 必须是 `12.0`，不是就直接失败——避免"以为支持 iOS 12 其实不支持"。

⚠️ **Xcode 版本是硬约束**：Xcode 26 手动填 `IPHONEOS_DEPLOYMENT_TARGET=12.0` 仍然有效，
但 Xcode 27 的 SDK 地板已抬到 **iOS 15**，届时 workflow 会在「选择 Xcode」那步直接报错。
真到那天，要么换仍带 Xcode ≤ 26 的镜像，要么放弃 iOS 12（改 15.0）。

### 本地（Mac）

```bash
brew install xcodegen
xcodegen generate
open myTvFilePlayer.xcodeproj   # 选自己的签名 team 后可以直接真机调试
```

工程文件（`.xcodeproj`）不进仓库，由 `project.yml` 现生成，避免 pbxproj 手工冲突。

图标是脚本画的，重生成：

```bash
python tools/gen_icons.py     # 需要 Pillow
```

---

## 四、目录结构

```
project.yml                     XcodeGen 工程定义（iOS 12.0 / arm64 / Swift 5）
Support/Info.plist              ATS 放行明文 http、横屏、Dark、本地网络说明
Resources/LaunchScreen.storyboard
Resources/Assets.xcassets/      AppIcon 全套 18 张（脚本生成）

Sources/
  AppDelegate.swift             窗口 + UINavigationController
  Net/Ssdp.swift                M-SEARCH 组播发现（BSD socket）
  Net/UpnpClient.swift          rootDesc 解析 + SOAP Browse + DIDL-Lite
  Net/XmlTree.swift             XMLParser → 轻量 DOM（替代 Android 的 XmlPullParser）
  Net/Http.swift                同步 HTTP 封装 + 后台队列
  Model/MediaNode.swift         DlnaServer / MediaItem / 自然排序 / 格式化
  Model/Prefs.swift             断点续播（UserDefaults）
  UI/Theme.swift                配色 + 代码画的媒体图标
  UI/CardCell.swift             网格卡片
  VC/ServerListVC.swift         第一屏：服务器列表 + 手动 IP
  VC/BrowseVC.swift             第二屏：目录网格 + 分页 + 上拉加载
  VC/PlayerVC.swift             第三屏：AVPlayer + 手势 + 播放列表
```

---

## 五、与 Android 版的差异（移植时踩到的）

| 点 | Android | iOS | 为什么 |
|---|---|---|---|
| XML 解析 | `XmlPullParser` | `XMLParser` + 自建 DOM 树 | iOS 没有拉模式解析器；DIDL 只有两层，建树更直观 |
| CDATA | `CDSECT` 事件 | **必须实现 `foundCDATA`** | `XMLParser` 对 CDATA 不回调 `foundCharacters`，漏了就会解析不到 DIDL（不少服务器把 Result 包在 CDATA 里） |
| 组播 | 需要 `MulticastLock` | 不需要 | iOS 无此机制，但仍要 `IP_MULTICAST_LOOP=0`、`TTL=2` |
| 明文 http | 无限制 | Info.plist `NSAllowsArbitraryLoads=true` | 不开则 SOAP 和 AVPlayer 全部失败 |
| 播放 | `MediaPlayer` | `AVPlayer` + `AVPlayerLayer` | `replaceCurrentItem` 复用同一个播放器切集，不重建 layer |
| 进度 | `Handler` 500ms | `addPeriodicTimeObserver` 0.4s | 顺带在回调里轮询 `AVPlayerItem.status`，比 KVO 少一堆状态 |
| 列表 | `ListView` + `BaseAdapter` | `UICollectionView` + FlowLayout | 3 列网格（iPad 5 列）；iOS 12 没有 CompositionalLayout |
| 目录栈 | 手工 `pathStack` | `UINavigationController` 压栈 | 交给系统管，返回手势也免费 |
| 键盘/遥控 | `dispatchKeyEvent` | 手势 | iPhone 没有方向键 |
| 图标 | PNG drawable | Core Graphics 现画 | 避免为 6 个图标塞资源；iOS 12 没有 SF Symbols |

---

## 六、已知限制

- **未签名**：装一次要重新签一次（免费 Apple ID 7 天），这是没有开发者证书的必然代价。
- **HEVC / 4K / mkv**：`AVPlayer` 不支持的容器与编码会直接报错，播放器会提示并自动跳下一集（不做预判）。
- **图片项**：能在列表里看到，但点了会提示"暂不支持播放图片"。
- **转码流（`DLNA.ORG_CI=1`）**：能播就播，播不了同样走报错跳集逻辑。
- **iOS 12.0–12.1 设备**：已设置 `ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES=YES`，理论上兼容，但只在 12.5.8 上有验证条件（12.5.8 自带 Swift 5 runtime）。

---

## 七、许可

个人自用项目，无许可声明。
