# SailorAI

A modern AI chat application for Sailfish OS supporting multiple LLM providers with real-time streaming capabilities.

**Status:** Actively developed with agentic coding (Claude Code). Core chat, multi-provider support, streaming, image/document upload, Markdown rendering, web tools and conversation history are implemented. Tested most thoroughly with remote ollama.com endpoints; other providers are supported but less regularly exercised. Some features are still evolving.

## 🚀 Features

### Multi-Provider Support
- **OpenAI Compatible APIs** (ChatGPT etc.)
- **Anthropic Claude** - not tested
- **Google Gemini** 
- **On this device**: a local model through `bmoe-server` on the phone, without a key or internet; slow, needs several GB of memory (🤖 AI-generated, device check pending; [docs/LOCAL_MODEL.md](docs/LOCAL_MODEL.md))

### Real-Time Streaming
- **Live text streaming** for supported providers (OpenAI, Anthropic)
- **Smooth typing animation** with visual indicators
- **Real-time response** as the AI generates content
- **Robust error handling** with partial content preservation

### Advanced Provider Management
- **Dynamic provider aliases** - create custom configurations
- **Multiple instances** of the same provider type
- **Favorite model selection** per provider
- **Real-time model fetching** from provider APIs
- **Connection testing** and availability checking

### Smart Chat Experience
- **Persistent conversations** with SQLite database
- **Message history** with timestamps and copy functionality
- **Auto-scroll** during streaming responses
- **Thinking** of the model is shown live, kept with the message and never sent back (OpenAI-compatible, on-device, Ollama; 🤖 ⚙️, device check pending)
- **Role alternation** ensuring proper conversation flow
- **Retry functionality** for failed messages
- **Branch and regenerate** (long press on a message): continue a chat from any message in a new one, regenerate an answer and switch between its variants, look at the variants of older answers and continue from one of them; an answer cut off by the end of the app is kept (🤖 ⚙️, device check pending; [docs/CHAT_MODEL.md](docs/CHAT_MODEL.md))
- **Answers keep running when you leave a chat** (saved when done; stop them from the chat, the chat list or the cover)
- **Landscape** on the phone: every page rotates (camera and QR scan stay portrait); forms, bubbles and cards keep a readable width (🤖 AI-generated, device check pending)
- Short first-use hints on the pages (pull-down menu, tab swipe, assistant sources, proposal cards, folder access), shown twice; Settings → About has "Show hints again" and a "Getting started" list

### Personal Assistant (private builds)
- Optional tools for the chat: folders on the device or in Nextcloud, the Sailfish calendar (incl. Exchange; new events only into one calendar you choose) and mail (read only; the assistant can propose mail drafts that you save into the account's Drafts folder and send yourself from the Mail app, the app never sends), each switched on in Settings → Assistant. Normal chats can use the folders too: Chat options → "Folder access" (per chat, off by default). Needs the `Privileged` sandbox permission, so this is meant for private installation, not the Harbour store.
- Calendar events can go in directly (default) or, with "Ask before changing the calendar", as a proposal card in the chat with *Add to calendar* / *Change* / *Dismiss*; scheduled runs only propose. Open cards are listed in "To review".
- "To review" is the action dashboard: everything that waits for your decision (event proposals, note proposals, suggested to-dos, "done" suggestions, due tasks) in one list, each row with the chat it came from (tap to open it), "Dismiss all" per kind and the decisions of today; a card decided in the chat disappears there and the other way round.
- The assistant can only propose a note for its memory: a card with *Save* / *Edit* / *Dismiss* in the chat and in "To review" (also from the morning briefing); nothing is kept without your *Save* (🤖 AI-generated, device check pending).
- Up to 200 notes: each request carries only the pinned notes and those that match the message, within a budget you set in Settings → Assistant; the assistant can search the others, and optionally the model picks the notes with one extra short request (🤖 AI-generated, device check pending).
- The assistant can propose changing or removing a note, and "Audit notes" (Settings → Assistant → Notes, after a dialog with the cost) lets the model suggest merging duplicates and removing outdated or contradicting notes; every suggestion is a card in "To review", nothing changes without your tap (🤖 AI-generated, device check pending).
- With "Allow changing and deleting events" (off by default) the assistant can move, change or delete single events, but only in the calendar you chose for new events (never recurring events or other calendars), directly or as a *Move* / *Delete* card, depending on the same "Ask" switch ([docs/ASSISTANT.md](docs/ASSISTANT.md) "Changing and deleting events"; not yet run on the device).
- A scheduled assistant task such as the morning briefing starts by itself at its time while the app is running, also in the background ("Start in the background", on by default); a closed app runs nothing (🤖 AI-generated, device check pending; [docs/ASSISTANT.md](docs/ASSISTANT.md) "Tasks in the assistant").
- Status: 🤖 AI-generated, human production testing pending. Details and limits: [docs/ASSISTANT.md](docs/ASSISTANT.md), [docs/SFOS_SANDBOX_NOTES.md](docs/SFOS_SANDBOX_NOTES.md).

### User Experience
- **Native Sailfish UI** with Silica components
- **Dark/Light theme** support
- **Persistent settings** - remembers last provider/model choice
- **Comprehensive debug logging** (4 levels: None, Normal, Info, Verbose)
- **Multi-language support** (German, French, Finnish)

## 📦 Installation

### Harpoon (recommended)
Add `https://github.com/conradhuebler/harbour-sailorAI` in
[Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon). It installs and updates the RPM of the latest
[release](../../releases).

### Releases
Changes for users are in [CHANGELOG.md](CHANGELOG.md); its section with the tag's number is the text of the release. Every tag such as `0.3.0` builds the package in GitHub Actions and publishes
`harbour-sailorAI-<version>-1.noarch.rpm` as a [release](../../releases) (the tag must equal the version in
`rpm/harbour-sailorAI.spec` and `.yaml`). The package is `noarch`: nothing is compiled, one file runs on every
device architecture. The app needs the `Privileged` permission (calendar, accounts and mail of the system), so it is
not meant for the Jolla Harbour store.

### Building it yourself
`scripts/build-rpm.sh` (needs `rpmbuild` and `lrelease`); run `scripts/run-tests.sh` first. Install with
`devel-su rpm -U --replacepkgs --force <rpm>`.

## ⚙️ Setup

### 1. Configure Providers
1. Open **Settings** from the app menu
2. Tap **"Add Provider Alias"**
3. Choose provider type and configure:
   - **Name**: Custom name for this configuration
   - **API URL**: Provider endpoint (pre-filled defaults available)
   - **API Key**: Your provider's API key
   - **Description**: Optional description

### 2. Provider-Specific Setup

#### OpenAI Compatible (ChatGPT)
- **URL**: `https://api.openai.com/v1` (OpenAI) or any other 
- **API Key**: Your OpenAI API key or GWDG credentials
- **Streaming**: ✅ Supported

#### Anthropic Claude
- **URL**: `https://api.anthropic.com/v1`
- **API Key**: Your Anthropic API key
- **Streaming**: ✅ Supported

#### Google Gemini
- **URL**: `https://generativelanguage.googleapis.com/v1beta/models`
- **API Key**: Your Google AI Studio API key
- **Streaming**: ❌ Not supported (instant response)

#### On this device (bmoe-server)
- Needs `bmoe-server` and a model in `~/saillm` on the phone (not part of SailorAI)
- Create the service once: `ssh defaultuser@<phone> 'bash -s' < scripts/install-bmoe-unit.sh` (Xperia 10 III: `'bash -s -- --ctx 8192'`)
- Settings → Add provider → type "On this device" (address filled in, no key); tap the provider to start and stop the server
- Same place: thinking off, limited (default, 512 tokens) or free, and the maximum answer length (default 4096 tokens) (🤖 ⚙️, device check pending)
- After an update from a version without this provider, close the app completely once (new sandbox permission)

## 🔧 Usage

### Starting a Chat
1. Launch SailorAI
2. Create a new conversation or select existing one
3. Choose your preferred provider and model
4. Start chatting!

### Switching Providers/Models
- Tap the provider button at the bottom of the chat
- Select different provider alias and model
- Your choice is automatically saved

### Streaming Responses
- **OpenAI/Anthropic/Ollama**: Watch responses appear in real-time
- **Gemini**: Instant full response (no streaming)
- Answers that use tools are streamed too (OpenAI-compatible, on-device, Ollama), and a status line shows what the model does, for how long and how fast (🤖 ⚙️, device check pending)

### Debug Information
Access via Settings → Debug Level:
- **0 - None**: Production mode, minimal logging
- **1 - Normal**: Errors and important events
- **2 - Informative**: API calls and provider switches
- **3 - Verbose**: All operations, complete HTTP requests

## 🛠️ Development

### Architecture
- **Frontend**: QML/QtQuick with Sailfish Silica components
- **Backend**: JavaScript API layer with XMLHttpRequest
- **Database**: SQLite via QtQuick.LocalStorage
- **Configuration**: Nemo.Configuration for persistent settings

### Key Components
- **`LLMApi.js`**: Unified provider interface with streaming support
- **`ChatPage.qml`**: Main chat interface with real-time updates
- **`SettingsPage.qml`**: Provider configuration and debug controls
- **`DebugLogger.js`**: Comprehensive logging system

### Tests
- `scripts/run-tests.sh` runs the desktop checks (duplicate QML members, syntax, translations, JS logic tests, photo resize) before a build; pages need the device. See [tests/README.md](tests/README.md).

### Build Requirements
- Sailfish OS SDK
- Qt5 (Core, Qml, Quick)
- sailfishapp >= 1.0.3

### Runtime Dependencies
- sailfishsilica-qt5 >= 0.10.9
- Nemo.Configuration

## 📝 Configuration

Settings are stored in:
- **Provider Aliases**: `/SailorAI/provider_aliases`
- **Debug Level**: `/SailorAI/debug_level`
- **Last Selection**: `/SailorAI/last_selected_alias` and `/SailorAI/last_selected_model`

## 🐛 Troubleshooting

### Connection Issues
1. Check API key validity in provider settings
2. Test connection using "Test Connection" in provider menu
3. Verify network connectivity
4. Enable debug logging (Level 2-3) to see HTTP requests

### Streaming Not Working
- Ensure provider supports streaming (OpenAI, Anthropic, Ollama)
- Check debug logs for streaming enablement messages
- Gemini doesn't support streaming - this is expected

### Empty Responses
- Check API key permissions
- Verify model availability for your provider
- Review conversation history for role alternation issues

## 📄 License


## 🤝 Contributing



## 📞 Support

