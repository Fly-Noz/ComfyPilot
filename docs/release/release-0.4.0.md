# ComfyPilot 0.4.0 —— Director 分镜编辑与蒙版画笔升级

发布日期：2026-12-09

> **HarmonyOS 用户请先看这里**
>
> 0.4.0 鸿蒙新版需要前往**华为应用市场**搜索「ComfyPilot」下载或更新；GitHub Release 不再提供鸿蒙 HAP。
>
> 由于应用市场审核和版本同步存在延迟，部分用户可能暂时仍看到旧版本。请稍后刷新应用市场或等待市场推送，不要从第三方渠道安装旧 HAP。

## 下载

- **Android**：`ComfyPilot-0.4.0.apk`，Android 8.0+，项目密钥签名，直接安装。
- **HarmonyOS NEXT**：华为应用市场搜索 `ComfyPilot` 更新，5.0.0(12)+。
- **iOS**：`ComfyPilot-unsigned.ipa`，iOS 17.0+，未签名安装包，需自行签名后安装。

## 本次更新

### MiniMax H3 Director 分镜编辑

- 新增 Director 专用卡片，集中展示任务类型、分辨率、总帧数、时长和分镜；
- 分镜内可直接编辑提示词，并同步写回 `segments`、`keyframes`、`shots`；
- 支持修改分镜时长，自动重算 `length`、`frameCount`、`start` 和 `totalFrames`；
- 支持分镜上移、下移、删除、复制和新建空白分镜；
- 支持识别并上传 `timeline_data` 中内嵌的首帧、尾帧图片。

### 蒙版画笔

- 画笔新增颜色选择；
- 新增 `5%–100%` 透明度调节；
- 橡皮擦支持按透明度部分擦除；
- 保留笔刷大小、撤销、清空和保存功能。

### iOS

- 同步 Director 分镜卡片和分镜结构编辑能力；
- 同步蒙版画笔颜色与透明度功能；
- 修复 Director 提示词保存、分镜删除确认等相关问题。

## 问题修复

- 修复分镜上移、下移后提示词不跟随分镜移动的问题；
- 修复 `±1s` 时长编辑使用四舍五入秒数导致丢帧的问题；
- 增删、排序分镜后同步 `runSelection`，避免“选择运行”指向错误分镜；
- 删除最后一个选中分镜时自动回退为全量运行；
- 同步根级 `durationSec` 以及 shots 的 `start/length/frameCount`；
- 统一归一化 `batchWorkspaces` 内的帧数和时长。

## 已知限制

- Director 编辑依赖服务端安装 MiniMax H3 Director 插件，并需要对应的 ComfyUI 版本和模型；
- 蒙版最终读取 alpha 通道，画笔颜色只影响编辑时的可视化；
- iOS 为未签名 IPA，安装前需要自行签名；后台保活受 iOS 系统限制；
- HarmonyOS 新版以华为应用市场为准，GitHub 不再提供 0.4.0 HAP；
- 应用市场审核和同步存在延迟，市场暂未显示 0.4.0 时请稍后重试。

## 反馈

遇到问题请在 GitHub Issues 反馈，并尽量附上：

- 平台与版本（Android / HarmonyOS / iOS，系统版本）；
- 复现步骤；
- 截图或录屏；
- 应用内诊断日志（如有）。

感谢反馈。
