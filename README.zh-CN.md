<p align="center">
  <img src="entry/src/main/resources/base/media/app_icon.png" width="120" />
</p>

<h1 align="center">XCube</h1>

<p align="center">
  基于 HarmonyOS 7 打造的原生 AI 智能体工作台与主动式伙伴。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/HarmonyOS-7_(API_26)-4285F4" alt="HarmonyOS 7" />
  <a href="./CHANGELOG.md"><img src="https://img.shields.io/badge/version-2.3.0-2ea44f" alt="版本 2.3.0" /></a>
  <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.3.0-2ea44f" alt="XCube 邀测群组" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="./README.md">English</a> · <a href="#主动式-ai-伙伴-ditto">Ditto</a> · <a href="#功能特性">功能特性</a> · <a href="#内置工具">内置工具</a> · <a href="#快速开始">快速开始</a> · <a href="./CHANGELOG.md">更新日志</a>
</p>

> [!CAUTION]
> 华为应用市场已升级邀请测试链接为公开群组链接，群组链接已添加至
> 
> <p align="center">
> <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.3.0-2ea44f" alt="XCube 邀测群组" /></a>
> </p>
> 
> 您可通过
> 
> - 链接内的指引安装 `AppTest`，或
> - 直接使用 HarmonyOS 6.0.4.300 及以上版本的手机/平板 **HarmonyOS 系统浏览器**点击此[链接](https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest)来安装 `AppTest`，或
> - 复制 `https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest` 到 **HarmonyOS 系统浏览器** 来安装 `AppTest`，
> 
> 以持续获得 XCube 的更新支持并通过 AppTest 直接向我们反馈。邀请码链接将不再更新。

> [!NOTE]
> XCube 延续自 [YANGZX22/chatcube](https://github.com/YANGZX22/chatcube)，最初分支自 [LongLiveY96/ChatCube](https://github.com/LongLiveY96/ChatCube)，完整保留两个早期版本的版权与 MIT 许可声明。

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/introducing-xcube-dark.webp" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/introducing-xcube-light.webp" />
    <img alt="Introducing XCube" src="docs/assets/introducing-xcube-light.webp" width="100%" />
  </picture>
</p>

---

## 最新截图

<p align="center">
  <img alt="XCube — 一界三态，随境而展" src="docs/assets/xcube-showcase-zh.png" width="100%" />
</p>

## 主动式 AI 伙伴 Ditto

**Ditto** 是 XCube 内置的主动式 AI 伙伴，在专属桌面里替你安静盯住重要的事，只在真正值得的时候轻声提醒。

- **三类关照形态**：支持创建 **AI 关照**（持续跟进科技热点、行情或项目进展，定时汇总整理或提前备稿，并由模型自主判断是否值得提醒）、**简单提醒**（本地定时触发，支持单次/每天/工作日/每周/每月，一次性提醒到期自动清理）与**倒计时**（快捷档位与自定义分钟数）。
- **克制节奏与预算可控**：可在设置中指定专属 Ditto 模型、巡检频率与每日 Token 预算进度条，也能在 Ditto 桌面一键立即整理。
- **随处召唤与置顶触达**：在任意对话中都能直接召唤 Ditto 记下简单提醒或 AI 关照；未读的 Ditto 卡片会自动置顶呈现在对话列表与平板侧边栏顶部。
- **严格只读与锁屏隐私**：按需授权访问的对话、邮件、知识库或本机文件均严格**只读**，Ditto 绝不替你对外发送任何消息；锁屏通知统一展示「您有新的未读消息」，并支持在通知栏直接点击「已读」免打开应用。

## 功能特性

XCube 完全使用原生 ArkTS 编写，将多模型对话、自主智能体工具链、有状态本地工作区与鸿蒙多形态视觉工艺融于一体。

### 多形态适配与视觉质感
- **一界三态，全形态原生适配**：深度适配直板机、双折叠展开态（两栏布局 + 悬浮竖向侧栏胶囊）与三折叠/平板宽屏（支持拖拽调节宽度的两/三栏工作台，工作区与内置浏览器侧栏联动）。
- **12 套纸艺故事主题与每日一言**：覆盖剪纸星辰、层叠远景、版画草木、线描水境、标点语境、窗格光影 6 大画风 × 2 套作品，均配备深浅配色、横竖屏自适应插画与同步的留白**每日一言**，并支持开启**动态每日一言**与**全局主题壁纸**。
- **无痕对话（Incognito）**：新对话页一键进入专属深色剧场画布，对话绝不落盘，折叠切换一/二/三屏时无感保持，离开经确认后彻底销毁。
- **沉浸光感与自定义字体**：支持卡片/按钮与导航栏独立材质档位（强/均衡/弱）、GPU 渲染原生动态图标及 23 类个性化对话图标；中英文统一支持系统默认、内置衬线体（含思源宋体）及导入本机 TTF/OTF 字体。

### 模型管理、计费与一键配置
- **15+ 预设服务商**：内置 OpenAI、Claude、Gemini、DeepSeek、Grok、Ollama、OpenRouter、SiliconFlow、Qwen、Kimi、智谱、豆包、MiniMax、AiHubMix、MiMo，并支持添加 OpenAI（Chat Completions / Responses）、Anthropic 与 Gemini 规范的自定义端点。
- **推理强度与用量统计**：自动发现并记忆各模型的推理强度档位；单条回复展示首字延迟（TTFT）、耗时、吐字速率、缓存命中率与预估费用，并支持按日历区间统计用量与工具调用活跃度。
- **精细计费与余额查询**：支持多币种、缓存命中/未命中分价、最多 3 段峰谷分时计费、法定休息日谷价，以及多服务商并发余额查询。
- **AI 一键填写配置**：在服务商管理右上角点击**一键填写**（内置 `model-config` 技能），由模型联网检索并自动完善最大上下文长度、计费参数与余额查询接口。

### 智能体协作与本地工作区
- **内置浏览器**：模型可经授权打开网页、点击、输入、滚动、查看页面源码与资源；遇到验证码或人机验证框时主动提示用户接管，支持随时接管/交还与受控关闭。
- **有状态 Linux / Bash 与 Python 工作区**：每段对话拥有独立的沙箱 Linux 虚拟文件系统与 POSIX/Bash 终端，内置 `awk`、`jq`、`yq`、`git`、`patch`、`tar`/`zip`、V8 Node.js 与 SQLite3，并集成独立隔离的 Pyodide Python 运行环境（原生挂载中文字体，按需授权联网权限）。
- **多轮并行子智能体**：主模型可同时派出最多 3 个子智能体并行调研或处理文档，通过 `agentId` 多轮追问与纠偏，并在实时预览面板查看执行进度。
- **本地知识库（RAG）**：关键词 + 向量混合检索（2-in-1 设备支持原生 ArkData Embedding，其他设备可使用 OpenAI 兼容向量模型），内置 DOCX/XLSX/PPTX 结构解析、本地 OCR 与邮件一键导入。
- **Skill Tree、在线发现与 MCP**：支持导入单技能或多技能目录 **Skill Tree**（`SKILL.md`、`.skill`、ZIP 或文件夹），支持 AI 联网搜索、下载并导入 Skill，接入远程 Streamable MCP Server，并在输入框通过斜杠命令（`/models`、`/reasoning`、`/canvas`、`/plan`、`/goal`、`/compact`、`/skill:`）快速调用。

### 交互体验、播报、分享与同步
- **运行时灵活控制**：输出期间发送后续消息支持**引导**（思考中也会立即中断并注入新内容）、**排队**或**发送时决定**。
- **置顶、回溯与跨对话深度链接**：支持置顶对话、侧边栏与滚轮历史概览、消息版本分支、划词批注、会话图片画廊，以及**对话深度拷贝链接**（`read_linked_conversation`）供模型按需跨对话读取上下文。
- **编辑社风格长图分享**：纸感长图卡片完整渲染 8 类自定义引用框，纯文本复制与分享自动剥离 Markdown 符号，并配备统一描边样式的多选模式。
- **后台语音播报与离线语音输入**：支持鸿蒙本地 TTS、DeepSeek TTS、MiMo TTS 与 ElevenLabs，带分段流式缓存、**后台持续播放、系统播控中心（AVSession）与专属专辑封面**；内置 SenseVoice 离线语音识别。
- **v2.0 全量同步与原生更新**：全新导入导出与 WebDAV 同步完整覆盖会话、置顶、知识库（导入自动重建索引）、Python 工作区、图标、自定义字体、Ditto 本地文件与工具调用统计；优先接入华为应用市场（AGC `updateManager`）检查更新并自动回退至 GitHub Releases。

## 内置工具

| 工具 | 说明 |
| --- | --- |
| **Ditto 伙伴** | 在对话中直接召唤 Ditto 创建 AI 关照、简单提醒或倒计时 |
| **联网搜索** | 支持 Bing（本地）、Brave、Tavily、Exa、博查与 DeepSeek，并可配置每轮检索预算 |
| **内置浏览器** | 实时网页浏览、表单交互、页面资源查看、验证码提示接管、人工接管与受控关闭 |
| **工作区（Linux / Python）** | 有状态沙箱 Linux/Bash 终端、文件管理与 Diff 预览、Node.js 及 Pyodide Python 执行 |
| **子智能体** | 最多 3 路并行子智能体协作，支持多轮追问与实时预览 |
| **知识库检索** | 按需对本地文档（PDF/DOCX/XLSX/PPTX）、图片和已导入邮件执行混合 RAG 检索 |
| **Skill 与 Skill Tree** | 按需读取用户技能或多技能目录、联网发现并导入 Skill，内置 `theme-design` 与 `model-config` |
| **跨对话引用** | 粘贴已复制的对话链接，供模型按需读取关联历史对话（`read_linked_conversation`） |
| **Canvas 与计划模式** | 对话旁共享可编辑 Markdown 文档（`Canvas`）与持久化多步进度面板（`/plan`） |
| **上下文压缩** | 将较早对话压缩为摘要以释放上下文空间（`/compact`） |
| **向用户提问** | 模型遇到关键歧义时弹出交互式确认卡片 |
| **文档与图片工具包** | PDF、图片、DOCX、XLSX 优先原生直传多模态模型，否则本地解析文本或回退 Core Vision Kit OCR |
| **视觉理解**<sup>*</sup> | 原生视觉模型直传原图；纯文本模型可通过可选伴随网关接入 [ModLens](https://github.com/liustack/modlens) |
| **数学绘图** | 基于 [VChart](https://ohpm.openharmony.cn/#/cn/detail/@visactor%2Fharmony-vchart) 生成折线图、柱状图、饼图、散点图、桑基图与词云图 |
| **地图、导航与常用地点**<sup>#</sup> | 集成 HarmonyOS Map Kit 地点与多方案路线展示、常用地点标签及花瓣地图导航拉起 |
| **日程与邮件** | 逐次确认的系统日历读写，以及经安全凭据授权的 IMAP 读信（含附件解析）与 SMTP 发信 |

<sub><sup>*</sup> **ModLens（可选）**：按 [`tools/modlens-gateway/README.md`](tools/modlens-gateway/README.md) 部署伴随网关后，在 **设置 → 工具中心 → 视觉理解** 填写地址并启用；具备原生视觉能力的模型会自动跳过网关。</sub><br/>
<sub><sup>#</sup> **地图与常用地点**：标签仅存本地，需授予位置与地图权限。本地编译前请在 DevEco Studio 的 **File → Project Structure → Signing Configs → Enable open capabilities** 中开启 **Map Kit**（若 Profile 早于该配置请重新下载）。</sub>

## 快速开始

### 1. 通过 `AppTest` 接受邀请并保持更新（推荐）

XCube 测试群组链接

<p align="center">
<a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.3.0-2ea44f" alt="XCube 邀测群组" /></a>
</p>

您可通过

- 链接内的指引安装 `AppTest`，或
- 直接使用 HarmonyOS 6.0.4.300 及以上版本的手机/平板 **HarmonyOS 系统浏览器**点击此[链接](https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest)来安装 `AppTest`，或
- 复制 `https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest` 到 **HarmonyOS 系统浏览器** 来安装 `AppTest`，

以持续获得 XCube 的更新支持并通过 AppTest 直接向我们反馈。邀请码链接将不再更新。

### 2. 本地编译

**环境要求**：HarmonyOS 7（`API 26.0.0+`）设备与 [DevEco Studio ≥ 26.0.0](https://developer.huawei.com/consumer/cn/deveco-studio/)。

```bash
git clone https://github.com/YANGZX22/XCube.git
cd XCube
cp build-profile.json5.example build-profile.json5
# 编辑 build-profile.json5，填入签名配置
```

**配置离线语音识别模型** *（体积较大，未纳入 Git）*：
1. 下载 [sherpa-onnx SenseVoice](https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17.tar.bz2)（支持中、英、日、韩、粤语）。
2. 解压后将 `sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17` 目录放入 `entry/src/main/resources/rawfile/`。
3. 使用 DevEco Studio 打开项目并运行到目标设备。

### 3. 侧载 HAP（已停止发布）

历史 HAP 包可在 [Releases](https://github.com/YANGZX22/XCube/releases) 获取，通过 [Auto-installer](https://github.com/likuai2010/auto-installer/) 或 [DevEco Testing](https://developer.huawei.com/consumer/cn/deveco-testing/) 安装。

> [!NOTE]
> 华为签名服务器限制中国大陆以外 IP 访问；自签名侧载应用默认有效期 14 天，完成[开发者实名认证](https://developer.huawei.com/consumer/cn/verified/enrollment)后可延长至 180 天。

## 许可证

[MIT](./LICENSE) — 完整保留 LongLiveY96 原始 ChatCube 与 YANGZX22 后续版本的版权声明。
