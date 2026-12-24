<p align="center">
  <img src="entry/src/main/resources/base/media/app_icon.png" width="120" />
</p>

<h1 align="center">XCube</h1>

<p align="center">
  A native AI agent workbench &amp; proactive companion for HarmonyOS.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/HarmonyOS-7_(API_26)-4285F4" alt="HarmonyOS 7" />
  <a href="./CHANGELOG.md"><img src="https://img.shields.io/badge/version-2.3.0-2ea44f" alt="Version 2.3.0" /></a>
  <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.3.0-2ea44f" alt="XCube public testing group" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="./README.zh-CN.md">简体中文</a> · <a href="#ditto--proactive-ai-companion">Ditto</a> · <a href="#features">Features</a> · <a href="#built-in-tools">Built-in Tools</a> · <a href="#getting-started">Getting Started</a> · <a href="./CHANGELOG.md">Changelog</a>
</p>

> [!CAUTION]
> Huawei AppGallery has upgraded invitation testing links to public testing group links. Join the testing group via:
>
> <p align="center">
> <a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.3.0-2ea44f" alt="XCube public testing group" /></a>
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

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/introducing-xcube-dark.webp" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/introducing-xcube-light.webp" />
    <img alt="Introducing XCube" src="docs/assets/introducing-xcube-light.webp" width="100%" />
  </picture>
</p>

## Latest Screenshots

<p align="center">
  <img alt="XCube — One Space, Three Forms" src="docs/assets/xcube-showcase-en.png" width="100%" />
</p>

## Ditto — Proactive AI Companion

**Ditto** is XCube's built-in proactive AI companion, designed to quietly look after the things you care about without interrupting your flow.

- **Three modes of care** — Create **AI Care** watches (continuously follow news, markets, or ongoing topics, prepare briefings or drafts ahead of time, and let the model judge when an update truly warrants a nudge), **Simple Reminders** (local scheduled reminders for one-time, daily, weekday, weekly, or monthly cadences with automatic cleanup of finished one-shots), and **Countdowns** (quick presets or custom durations).
- **Calm pacing & budget control** — Configure a dedicated Ditto model, custom check-in intervals, daily Token budgets with live usage progress, and one-tap manual organize right from Ditto's desk.
- **Summon from anywhere** — Ask your assistant inside any conversation to hand off a reminder or AI watch directly to Ditto; unread Ditto cards pin cleanly to the top of your conversation list and tablet sidebar.
- **Restrained & privacy-first** — Optional access to conversations, email, knowledge base, or local files is strictly **read-only**—Ditto never sends external messages on your behalf. Lock-screen notifications stay discreet (`"You have a new unread message"`) and support one-tap **Mark as Read** directly from the shade.

## Features

Built entirely in native ArkTS, XCube brings multi-model chat, autonomous agent workflows, stateful local workspaces, and deep HarmonyOS multi-form-factor craft into a single app.

### Adaptive Form Factors & Visual Craft
- **One Space, Three Forms** — Native responsive layouts for smartphones, dual-fold devices (2-pane workspace with floating collapsed rail), and tri-fold / tablet displays (draggable 2- or 3-pane workbench with live Workspace / Browser side panes).
- **12 Story Themes & Daily Saying** — Six curated artistic styles × two editions (**Cut Paper**, **Horizon**, **Botanical**, **Line & Water**, **Punctuation**, **Window Light**) with matched light/dark palettes, aspect-aware portrait & landscape illustrations, paired **Daily Saying** quotes (with optional dynamic refresh), and an optional global theme wallpaper toggle.
- **Incognito Chat** — One-tap zero-persistence private conversations in a dedicated dark-velvet canvas. Never written to local storage, preserved seamlessly across single/dual/triple-screen folds, and permanently wiped on exit with confirmation.
- **Immersive Light & Custom Typography** — Independent material presets (Strong / Balanced / Weak), GPU-rendered native dynamic icons with 23 personalized conversation icon categories, and unified custom CJK/Latin fonts (system default, built-in serif, or imported TTF/OTF).

### Models, Billing & Auto-Configuration
- **15+ preset providers** — OpenAI, Claude, Gemini, DeepSeek, Grok, Ollama, OpenRouter, SiliconFlow, Qwen, Kimi, Z.ai (Zhipu), Doubao, MiniMax, AiHubMix, and MiMo, plus custom OpenAI (Chat Completions / Responses), Anthropic, and Gemini endpoints.
- **Reasoning & cost visibility** — Automatic reasoning effort discovery and per-model memory; per-reply TTFT, token speed, cache hit rate, and estimated cost with calendar-range usage & tool-call analytics.
- **Granular billing & balance** — Multi-currency pricing, cache-hit/miss rates, peak/off-peak time windows, statutory rest-day off-peak pricing, and concurrent provider balance queries.
- **One-tap AI setup** — Use **Auto-Fill** in Provider Management (`model-config` skill) to look up and populate max context lengths, pricing, and balance endpoints automatically.

### Agent Workflows & Workspace
- **Built-in browser** — Live WebView browsing, interaction, and DOM/resource inspection with explicit approval, automatic user handoff on CAPTCHA / human-verification challenges, seamless takeover/handback, and guarded closing.
- **Stateful Linux & Python workspace** — Per-conversation sandboxed Linux virtual filesystem and POSIX/Bash shell with built-in CLI tools (`awk`, `jq`, `yq`, `git`, `patch`, `tar`/`zip`, V8 Node.js, SQLite3) plus isolated Pyodide Python execution with system CJK fonts and optional network access.
- **Parallel sub-agents** — Dispatch up to 3 independent sub-agents with isolated context and search budgets, follow up across multiple rounds via `agentId`, and watch progress in Live Preview.
- **Local knowledge base (RAG)** — Hybrid keyword + vector retrieval (native ArkData Embedding on 2-in-1 devices, or any OpenAI-compatible embedding model) with built-in DOCX/XLSX/PPTX parsing, local OCR, and one-tap email import.
- **Skill Tree, online discovery & MCP** — Import single skills or multi-skill **Skill Trees** (`SKILL.md`, `.skill`, ZIP, or folders), let AI search/download/import skills online, connect remote Streamable MCP servers, and invoke skills or slash commands (`/models`, `/reasoning`, `/canvas`, `/plan`, `/goal`, `/compact`, `/skill:`) from the composer.

### Chat Experience, Audio, Sharing & Sync
- **In-flight control** — Send follow-up messages while generating to immediately interrupt reasoning and **steer** the current run, **queue** for later, or choose per send.
- **Navigation, pinning & deep links** — Pinned conversations, sidebar & wheel history overview, conversation branching, quote annotations, unified image gallery, and cross-conversation deep links (`read_linked_conversation`) so models can read linked chats on demand.
- **Editorial sharing** — Redesigned paper-style long-image sharing with full rendering of 8 custom callout blocks, plus clean Markdown-stripped plain-text copy/share and unified multi-select.
- **Background TTS & offline ASR** — Four TTS engines (HarmonyOS offline TTS, DeepSeek TTS, MiMo TTS, and ElevenLabs) with chunked streaming cache, **background playback, AVSession system media controls & custom album cover**, plus local SenseVoice speech recognition.
- **v2.0 full sync & native updates** — Redesigned import/export and WebDAV sync backing up chats, pins, knowledge base (auto-reindexed on restore), Python workspaces, icons, custom fonts, Ditto files, and tool analytics; native AppGallery Connect update checks with GitHub Releases fallback.

## Built-in Tools

| Tool | What it does |
| --- | --- |
| **Ditto** | Summon Ditto directly from chat to create AI Care watches, Simple Reminders, or countdowns |
| **Web Search** | Real-time search via Bing (local), Brave, Tavily, Exa, Bocha, or DeepSeek with configurable per-round budgets |
| **Built-in Browser** | Live WebView browsing, interaction, DOM/resource inspection, CAPTCHA handoff, human takeover, and guarded closing |
| **Workspace (Linux / Python)** | Stateful sandboxed Linux/Bash terminal, file management, diff previews, Node.js, and Pyodide Python execution |
| **Sub-agent** | Parallel multi-round delegation to up to 3 sub-agents with live preview |
| **Knowledge Search** | On-demand hybrid RAG retrieval over local documents (PDF/DOCX/XLSX/PPTX), images, and imported emails |
| **Skill & Skill Tree** | Load user skills / multi-skill trees on demand, discover & import skills online, plus built-in `theme-design` and `model-config` |
| **Linked Conversation** | Paste a copied conversation link so models can read referenced chat history on demand (`read_linked_conversation`) |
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
<a href="https://appgallery.huawei.com/apptest/70LmFQDbucw"><img src="https://img.shields.io/badge/AppTest-2.3.0-2ea44f" alt="XCube public testing group" /></a>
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
