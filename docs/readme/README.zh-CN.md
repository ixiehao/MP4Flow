# MP4Flow

[English](../../README.md) · [简体中文](README.zh-CN.md) · [Français](README.fr.md) · [Русский](README.ru.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

<p align="center"><img src="../promotion/mp4flow-overview-zh.webp" width="790" alt="MP4Flow — 轻松转成 MP4 视频编辑更简单 批量转换、裁剪、截取与合并视频。"></p>

**轻量、顺手的 macOS 视频剪辑与转换工具。** 免费开源，本机处理。 可按需下载安装兼容播放引擎；视频转换仍可能需要本机安装 FFmpeg 与 ffprobe。

[**下载 Mac 版**](https://github.com/ixiehao/MP4Flow/releases/latest) · [官方网站](https://ixiehao.github.io/MP4Flow/zh/) · [反馈问题](https://github.com/ixiehao/MP4Flow/issues/new/choose)

**运行要求：** macOS 13+ · Apple 芯片或 Intel · FFmpeg 和 ffprobe（安装方法见下方）。

<img src="../../website/assets/screens/mp4flow-v150-queue-zh-1120.webp" alt="MP4Flow 中文界面，转换队列中使用 Tears of Steel 电影片段" width="790" />

## 主要功能

| 功能 | 能帮你做什么 |
| --- | --- |
| **智能转换** | 单个或批量转成 MP4。兼容的视频直接复制，需要时使用可用的硬件加速。 |
| **视频合并** | 按队列顺序拼接未编辑片段。规格一致时直接合并，也可选择兼容合并统一规格。 |
| **导出设置** | 设置目标体积、选择音轨，保留或烧录文字字幕。 |
| **队列恢复** | 退出后保留队列与设置。下次打开，手动重新开始未完成任务。 |
| **剪切** | 打开 **剪切 → 多段剪辑**。 在同一条视频上添加多个切点，逐段预览、删除或恢复，再将保留的片段导出为一个 MP4。 在视频预览上用滚轮或触控板定位，按住 Option 可微调。 |
| **裁切** | 拖动画框或输入尺寸，去掉多余的画面边缘。 |
| **旋转** | 旋转 90° 或 180°，保持原有画面比例。 |
| **比例矫正** | 修正画面拉伸，支持实时预览、常用比例和自定义比例。 |
| **画面提亮** | 调节亮度，温和提亮暗部。边调整边预览，让偏暗画面更易看清。 |
| **轻度降噪** | 减轻暗部画面中的噪点。按需开启，让提亮后的画面更干净。 |

[NextFramePlayer](https://github.com/ixiehao/NextFramePlayer) 是一款支持精确帧定位的原生 macOS 视频播放器，其 NextFramePlayerKit 0.3.1 为 MP4Flow 的剪辑预览提供播放支持。

在队列中打开 **画面编辑**，裁切或矫正比例；提亮与降噪都在 **画面调整** 中。点击 **应用编辑**，再 **开始转换** 导出。

画面调整需要重新编码，暂不支持 HDR。轻度降噪默认关闭，可能轻微软化细节。

也可调整输出分辨率。视频始终在你的 Mac 上处理。

## 下载与安装

1. **安装应用。** [最新版本页面](https://github.com/ixiehao/MP4Flow/releases/latest). 按 Mac 芯片选择 DMG，打开后将 App 拖入「应用程序」。两版均通过 Developer ID 签名和 Apple 公证。Intel 已在 Rosetta 环境实测，Intel 实机及旧版支持系统仍待验收。

可选兼容后端采用 LGPL 2.1 或更新版本许可的 FFmpeg 与 libmpv。应用内附许可证及本地替换说明，完整对应源码、补丁与构建工具可在同一发行页面单独下载。 [对应源码及构建工具](https://github.com/ixiehao/MP4Flow/releases/latest).

需要兼容播放时，可在帮助菜单或剪辑窗口下载安装可选引擎。

2. **安装 FFmpeg 和 ffprobe。** 打开 MP4Flow，在菜单栏选择「帮助 → 检查依赖…」。

   - **已安装 Homebrew？** 如果缺少转换工具，点击「一键安装依赖」。
   - **还没有 Homebrew？** 按官网提示安装，并完成安装后显示的「Next steps」（如有）。然后回到 MP4Flow，点击「一键安装依赖」。 [打开 Homebrew 官网](https://brew.sh/)

   MP4Flow 会自动复检 FFmpeg 和 ffprobe。两项都已就绪后，即可开始转换。 [Homebrew 的系统要求](https://docs.brew.sh/Installation#macos-requirements)

3. **开始第一次转换。** 打开 MP4Flow，添加视频，保持「**智能转换（推荐）**」，选择画质，点击「**开始转换**」。

默认保存到原视频所在文件夹，不覆盖已有文件。点击「**打开文件夹**」即可找到结果。App 语言可在 Mac 菜单栏的「**语言**」中切换，也可选择「**跟随系统**」。

## 功能预览

| **剪切** | **裁切** |
| :---: | :---: |
| <img src="../../website/assets/screens/mp4flow-v162-trim-zh-840.webp" alt="剪切 — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-crop-zh-840.webp" alt="裁切 — MP4Flow · Tears of Steel" width="405" /> |
| **比例矫正** | **提亮与降噪** |
| <img src="../../website/assets/screens/mp4flow-v150-aspect-zh-840.webp" alt="比例矫正 — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-adjust-zh-840.webp" alt="提亮与降噪 — MP4Flow · Tears of Steel" width="405" /> |

**导出设置**

<img src="../../website/assets/screens/mp4flow-v161-export-zh-960.webp" alt="导出设置 — MP4Flow" width="620" />

演示素材：[Tears of Steel](https://mango.blender.org/) · (CC) Blender Foundation | mango.blender.org · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)。片段经编辑，截图经裁边与缩放。[素材说明](../MEDIA-CREDITS.md)。

## 遇到问题？

- **找不到 FFmpeg 或 ffprobe？** 安装后打开「**环境体检 → 重新检查**」。MP4Flow 不内置这两个工具。
- Developer ID 签名并通过 Apple 公证.
- **转换失败？** 先点「**重排失败项**」。若编辑或增强失败，可先用「智能转换」生成新 MP4，再添加新文件重试。仍有问题，请[反馈错误信息](https://github.com/ixiehao/MP4Flow/issues/new/choose)，附上 macOS 和 App 版本，不要公开私密视频。

## 转换前了解一下

MP4Flow 跳过封面，默认保留第一路实际视频和全部音轨。在 **导出设置** 中选择音轨、文字字幕或目标体积。体积为估算，压缩可能降低画质。容器元数据和章节书签默认移除；需要保留标题、作者或章节时，可在同一面板中开启。

烧录文字字幕需要 FFmpeg 支持 libass，例如 `brew install ffmpeg-full`。默认不保留字幕。队列与设置仅保存在本机，未完成任务需手动点击 **开始转换** 重新处理。

<details>
<summary>可选功能：智能增强放大</summary>

实验性功能，需要 Apple 芯片、macOS 27+，以及 Apple VideoToolbox 支持的放大倍率。暂不能同时裁切、旋转、矫正比例或调整画面；首次使用时，macOS 可能下载系统模型。普通调整分辨率只改变尺寸，不会恢复缺失的细节。

</details>

## 开源与许可

开发者：[ixiehao](https://github.com/ixiehao) · [MIT License](../../LICENSE)。使用 macOS 原生字体及 [Tabler Icons Outline](https://github.com/tabler/tabler-icons)（[MIT 许可说明](../../AppResources/ASSET_NOTICES.md)）。FFmpeg 单独安装，其许可取决于所用构建。

[从源码构建](../DEVELOPMENT.md) · [参与贡献](../CONTRIBUTING.md) · [隐私政策](../legal/PRIVACY.md) · [第三方声明](../legal/NOTICE.md)
