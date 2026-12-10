<p align="center">
  <img src="entry/src/main/resources/base/media/app_icon.png" width="120" />
</p>

<h1 align="center">XCube</h1>

<p align="center">
  基于 HarmonyOS 7 打造的原生 AI 智能体工作台。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/HarmonyOS-7_(API_26)-4285F4" alt="HarmonyOS 7" />
  <a href="./CHANGELOG.md"><img src="https://img.shields.io/badge/version-2.2.10-2ea44f" alt="版本 2.2.10" /></a>
  <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.2.10-2ea44f" alt="XCube 邀测群组" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="./README.md">English</a> · <a href="#功能特性">功能特性</a> · <a href="#内置工具">内置工具</a> · <a href="#快速开始">快速开始</a> · <a href="./CHANGELOG.md">更新日志</a>
</p>

> [!CAUTION]
> 华为应用市场已升级邀请测试链接为公开群组链接，群组链接已添加至
> 
> <p align="center">
> <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.2.10-2ea44f" alt="XCube 邀测群组" /></a>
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

## 界面截图

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/multi-tools.png" width="220" /><br/><sub>多工具组合工作</sub></td>
    <td align="center"><img src="docs/screenshots/new-python.png" width="220" /><br/><sub>Python 与第三方包</sub></td>
    <td align="center"><img src="docs/screenshots/answer-using-knowledge-base.png" width="220" /><br/><sub>本地 RAG 检索</sub></td>
    <td align="center"><img src="docs/screenshots/work-with-sub-agents.png" width="220" /><br/><sub>并行子智能体协作</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/map.png" width="220" /><br/><sub>集成地图与导航</sub></td>
    <td align="center"><img src="docs/screenshots/modlens.png" width="220" /><br/><sub>增强视觉理解</sub></td>
    <td align="center"><img src="docs/screenshots/complicated-projects.png" width="220" /><br/><sub>复杂工程处理</sub></td>
    <td align="center"><img src="docs/screenshots/workspace.png" width="220" /><br/><sub>会话工作区</sub></td>
  </tr>
</table>

## 功能特性

XCube 完全使用原生 ArkTS 编写，将多模型对话、自主智能体工具链、本地沙箱工作区与鸿蒙系统能力融于一体。

### 模型管理、计费与一键配置
- **15+ 预设服务商**：内置 OpenAI、Claude、Gemini、DeepSeek、Grok、Ollama、OpenRouter、SiliconFlow、Qwen、Kimi、智谱、豆包、MiniMax、AiHubMix、MiMo，并支持添加 OpenAI（Chat Completions / Responses）、Anthropic 与 Gemini 规范的自定义端点。
- **推理强度与用量统计**：自动发现并记忆各模型的推理强度档位；单条回复展示耗时、吐字速率、缓存命中率与预估费用，并支持按日历区间统计用量与工具活跃度。
- **精细计费与余额查询**：支持多币种、缓存命中/未命中分价、最多 3 段峰谷分时计费、法定休息日谷价，以及多服务商并发余额查询。
- **AI 一键填写配置**：在服务商管理右上角点击**一键填写**（内置 `model-config` 技能），由模型联网检索并自动完善最大上下文长度、计费参数与余额查询接口。

### 智能体协作与本地工作区
- **内置浏览器**：模型可经授权打开网页、点击、输入、滚动、查看页面源码与资源，支持用户随时接管或交还，并在用户操作过浏览器后对关闭行为二次确认。
- **会话工作区**：每段对话拥有独立的沙箱文件树（最多 64 个文件、512 个文件夹，单文件 16 MiB、总量 32 MiB），支持全量代码浏览、UTF-8 直接编辑以及主/子智能体共享 Pyodide Python 运行环境；按需开启单会话**完全权限**后可下载外部文件并安装兼容包。
- **多轮并行子智能体**：主模型可同时派出最多 3 个子智能体并行调研或处理文档，通过 `agentId` 多轮追问与纠偏，并在实时预览面板查看每个子智能体的执行进度。
- **本地知识库（RAG）**：关键词 + 向量混合检索（2-in-1 设备支持原生 ArkData Embedding，其他设备可使用 OpenAI 兼容向量模型），内置 DOCX/XLSX 结构解析、本地 OCR 与邮件一键导入。
- **Skill 与 MCP**：支持导入 `SKILL.md`、`.skill`、ZIP 或文件夹，接入远程 Streamable MCP Server，并在输入框通过斜杠命令（`/models`、`/reasoning`、`/canvas`、`/plan`、`/goal`、`/compact`、`/skill:`）快速调用。

### 交互体验、播报与视觉质感
- **运行时灵活控制**：输出期间发送后续消息支持**引导**（思考中也会立即中断并注入新内容）、**排队**或**发送时决定**。
- **高效回溯与阅读**：侧边栏会话管理、滚轮式历史概览与逐条步进导航、消息版本分支、划词批注、会话图片画廊预览，以及工作区与 Markdown 代码块独立的换行/行号开关记忆。
- **多引擎播报与离线语音输入**：支持鸿蒙本地 TTS、DeepSeek TTS、MiMo TTS 与 ElevenLabs，带分段缓存与可折叠悬浮进度条（支持自动反色与弹簧动效）；内置 SenseVoice 离线语音识别。
- **沉浸光感与手稿模式**：支持卡片/按钮与导航栏独立材质档位（强/均衡/弱）及自动反色，内置衬线书签风格的**手稿模式**，并可通过 `theme-design` 技能与 AI 对话定制浅/深色主题。
- **同步与隐私安全**：支持本地导入导出与 WebDAV 同步；敏感凭据存入系统安全资产库，所有关键工具操作均经用户显式授权。

## 内置工具

| 工具 | 说明 |
| --- | --- |
| **联网搜索** | 支持 Bing（本地）、Brave、Tavily、Exa、博查与 DeepSeek，并可配置每轮检索预算 |
| **内置浏览器** | 实时网页浏览、表单交互、页面资源查看、人工接管与受控关闭 |
| **工作区（Python）** | 会话文件管理、UTF-8 编辑、Pyodide Python 执行及授权后的下载与依赖安装 |
| **子智能体** | 最多 3 路并行子智能体协作，支持多轮追问与实时预览 |
| **知识库检索** | 按需对本地文档、图片和已导入邮件执行混合 RAG 检索 |
| **Skill** | 按需读取用户技能，内置 `theme-design`（配色设计）与 `model-config`（模型配置） |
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
<a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.2.10-2ea44f" alt="XCube 邀测群组" /></a>
</p>

您可通过

- 链接内的指引安装 `AppTest`，或
- 直接使用 HarmonyOS 6.0.4.300 及以上版本的手机/平板 **HarmonyOS 系统浏览器**点击此[链接](https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest)来安装 `AppTest`，或
- 复制 `https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest` 到 **HarmonyOS 系统浏览器** 来安装 `AppTest`，

以持续获得 XCube 的更新支持并通过 AppTest 直接向我们反馈。邀请码链接将保持在本页直至失效。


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
