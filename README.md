<p align="center">
  <img src="entry/src/main/resources/base/media/app_icon.png" width="120" />
</p>

<h1 align="center">XCube</h1>

<p align="center">
  A native AI agent harness for HarmonyOS 7.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/HarmonyOS-7_(API_26)-4285F4" alt="HarmonyOS 7" />
  <a href="./CHANGELOG.md"><img src="https://img.shields.io/badge/version-2.2.10-2ea44f" alt="Version 2.2.10" /></a>
  <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.2.10-2ea44f" alt="XCube public testing group" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="./README.zh-CN.md">简体中文</a> · <a href="#features">Features</a> · <a href="#built-in-tools">Built-in Tools</a> · <a href="#getting-started">Getting Started</a> · <a href="./CHANGELOG.md">Changelog</a>
</p>

> [!CAUTION]
> Huawei AppGallery has upgraded invitation testing links to public testing group links. Join the testing group via:
>
> <p align="center">
> <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.2.10-2ea44f" alt="XCube public testing group" /></a>
> </p>
>
> You can install `AppTest` by:
>
> - Following the instructions inside the link above, or
> - Opening this [link](https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest) directly in the **HarmonyOS System Browser** on a phone/tablet running HarmonyOS 6.0.4.300 or later, or
> - Copying `https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest` into the **HarmonyOS System Browser**,
>
> to receive continuous XCube updates and send feedback directly through AppTest. The legacy invitation-code link will no longer be updated.

> [!NOTE]
> XCube continues [YANGZX22/chatcube](https://github.com/YANGZX22/chatcube), originally forked from [LongLiveY96/ChatCube](https://github.com/LongLiveY96/ChatCube). Copyright and MIT license notices from both versions are preserved in full.

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/multi-tools.png" width="220" /><br/><sub>Multi-Tool Workflows</sub></td>
    <td align="center"><img src="docs/screenshots/new-python.png" width="220" /><br/><sub>Python & Packages</sub></td>
    <td align="center"><img src="docs/screenshots/answer-using-knowledge-base.png" width="220" /><br/><sub>Local RAG</sub></td>
    <td align="center"><img src="docs/screenshots/work-with-sub-agents.png" width="220" /><br/><sub>Parallel Sub-agents</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/map.png" width="220" /><br/><sub>Maps & Navigation</sub></td>
    <td align="center"><img src="docs/screenshots/modlens.png" width="220" /><br/><sub>Enhanced Vision</sub></td>
    <td align="center"><img src="docs/screenshots/complicated-projects.png" width="220" /><br/><sub>Complex Projects</sub></td>
    <td align="center"><img src="docs/screenshots/workspace.png" width="220" /><br/><sub>Conversation Workspace</sub></td>
  </tr>
</table>

## Features

Built entirely in native ArkTS, XCube brings multi-model chat, autonomous agent workflows, local workspaces, and system integrations into a single HarmonyOS app.

### Models, Billing & Auto-Configuration
- **15+ preset providers** — OpenAI, Claude, Gemini, DeepSeek, Grok, Ollama, OpenRouter, SiliconFlow, Qwen, Kimi, Z.ai (Zhipu), Doubao, MiniMax, AiHubMix, and MiMo, plus custom OpenAI (Chat Completions / Responses), Anthropic, and Gemini endpoints.
- **Reasoning & cost visibility** — Automatic reasoning effort discovery and per-model memory; per-reply timing, token speed, cache hit rate, and estimated cost with calendar-range usage analytics.
- **Granular billing & balance** — Supports per-model currency, cache-hit/miss rates, peak/off-peak time windows, statutory rest-day off-peak pricing, and concurrent provider balance queries.
- **One-tap AI setup** — Use **Auto-Fill** in Provider Management (`model-config` skill) to look up and populate max context lengths, pricing, and balance endpoints automatically.

### Agent Workflows & Workspace
- **Built-in browser** — Models can browse, click, type, scroll, and inspect pages with explicit approval, seamless human takeover/handback, and safe close guards.
- **Conversation workspace** — Per-conversation sandboxed file tree (up to 64 files / 512 folders, 16 MiB per file, 32 MiB total) with UTF-8 editing, full code view, and shared Pyodide Python execution. Optional per-conversation **Full Access** allows downloading files and installing compatible packages.
- **Parallel sub-agents** — Dispatch up to 3 independent sub-agents with isolated context and search budgets, follow up across multiple rounds via `agentId`, and watch progress in Live Preview.
- **Local knowledge base (RAG)** — Hybrid keyword + vector retrieval (native ArkData Embedding on 2-in-1 devices, or any OpenAI-compatible embedding model) with built-in DOCX/XLSX parsing, local OCR, and one-tap email import.
- **Skills & MCP** — Import `SKILL.md`, `.skill`, ZIP, or folders, connect remote Streamable MCP servers, and invoke skills or slash commands (`/models`, `/reasoning`, `/canvas`, `/plan`, `/goal`, `/compact`) directly from the composer.

### Chat Experience, Voice & Visual Craft
- **In-flight control** — Send follow-up messages while generating to immediately interrupt reasoning and **steer** the current run, **queue** for later, or choose per send.
- **Navigation & review** — Conversation sidebar, wheel history overview, step-by-step message jumping, conversation branching, quote annotations, unified image gallery, and independent wrap/line-number toggles for code blocks.
- **Read aloud & offline ASR** — Four TTS engines (HarmonyOS offline TTS, DeepSeek TTS, MiMo TTS, and ElevenLabs) with chunked streaming cache and a collapsible floating progress bar; local SenseVoice speech recognition.
- **Immersive Light & Manuscript Mode** — Independent material presets (Strong / Balanced / Weak) with automatic color inversion, an editorial **Manuscript** mode, and AI-designed custom light/dark palettes via the built-in `theme-design` skill.
- **Sync & privacy** — Local import/export, WebDAV sync, secure asset storage for credentials, and explicit user approval for sensitive tools.

## Built-in Tools

| Tool | What it does |
| --- | --- |
| **Web Search** | Real-time search via Bing (local), Brave, Tavily, Exa, Bocha, or DeepSeek with configurable per-round budgets |
| **Built-in Browser** | Live WebView browsing, interaction, DOM/resource inspection, human takeover, and guarded closing |
| **Workspace (Python)** | Sandboxed file management, UTF-8 editing, Pyodide Python execution, and permissioned downloads/packages |
| **Sub-agent** | Parallel multi-round delegation to up to 3 sub-agents with live preview |
| **Knowledge Search** | On-demand hybrid RAG retrieval over local documents, images, and imported emails |
| **Skill** | Load user skills on demand plus built-in `theme-design` and `model-config` workflows |
| **Canvas & Plan Mode** | Shared side-by-side Markdown document (`Canvas`) and persistent model-tracked checklists (`/plan`) |
| **Context Compaction** | Summarizes earlier turns to reclaim context window space (`/compact`) |
| **Ask User** | Interactive confirmation card when the model needs clarification |
| **Document Toolkits** | Native multimodal pass-through for PDF, images, DOCX, and XLSX, with page rendering or local OCR/text fallback |
| **Vision**<sup>*</sup> | Native vision pass-through, or [ModLens](https://github.com/liustack/modlens) visual analysis for text-only models via an optional companion gateway |
| **Math & Charts** | Interactive [VChart](https://ohpm.openharmony.cn/#/cn/detail/@visactor%2Fharmony-vchart) line, bar, pie, scatter, Sankey, and word-cloud visualizations |
| **Maps, Navigation & Places**<sup>#</sup> | HarmonyOS Map Kit search, multi-route highlight switching, saved place labels, and Petal Maps handoff |
| **Calendar & Email** | Approval-gated system calendar read/write and IMAP/SMTP email read/send with attachment parsing |

<sub><sup>*</sup> **ModLens (optional):** Deploy [`tools/modlens-gateway/README.md`](tools/modlens-gateway/README.md), then configure and enable **Settings → Tools → Vision**. Models with native vision bypass the gateway automatically.</sub><br/>
<sub><sup>#</sup> **Maps & Saved Places:** Saved labels stay local and require location/map permissions. Before building with maps, enable **Map Kit** in DevEco Studio under **File → Project Structure → Signing Configs → Enable open capabilities** and refresh your signing profile if needed.</sub>

## Getting Started

### 1. Join via `AppTest` & Stay Updated (Recommended)

XCube public testing group link:

<p align="center">
<a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.2.10-2ea44f" alt="XCube public testing group" /></a>
</p>

You can install `AppTest` by:

- Following the instructions inside the link above, or
- Opening this [link](https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest) directly in the **HarmonyOS System Browser** on a phone/tablet running HarmonyOS 6.0.4.300 or later, or
- Copying `https://appgallery.huawei.com/app/detail?id=com.huawei.hmsapp.apptest` into the **HarmonyOS System Browser**,

to receive continuous XCube updates and send feedback directly through AppTest. The legacy invitation-code link will no longer be updated.

### 2. Build Locally

**Requirements:** HarmonyOS 7 (`API 26.0.0+`) device and [DevEco Studio ≥ 26.0.0](https://developer.huawei.com/consumer/cn/deveco-studio/).

```bash
git clone https://github.com/YANGZX22/XCube.git
cd XCube
cp build-profile.json5.example build-profile.json5
# Fill in your signing configuration in build-profile.json5
```

**One-time ASR model setup** *(excluded from Git due to size)*:
1. Download [sherpa-onnx SenseVoice](https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17.tar.bz2) (zh / en / ja / ko / yue).
2. Extract and place `sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17` under `entry/src/main/resources/rawfile/`.
3. Open the project in DevEco Studio and run it on your device.

### 3. Sideload HAP (No longer updated)

Historical HAP builds are available under [Releases](https://github.com/YANGZX22/XCube/releases) for installation with [Auto-installer](https://github.com/likuai2010/auto-installer/) or [DevEco Testing](https://developer.huawei.com/consumer/cn/deveco-testing/).

> [!NOTE]
> Huawei signing servers restrict non-mainland China IPs. Self-signed sideloaded apps expire after 14 days by default (180 days after [Developer Real-Name Authentication](https://developer.huawei.com/consumer/cn/verified/enrollment)).

## License

[MIT](./LICENSE) — copyright notices for LongLiveY96's original ChatCube and YANGZX22's continuation are preserved in full.
