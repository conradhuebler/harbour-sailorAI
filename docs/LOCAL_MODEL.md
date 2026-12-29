# On this device: a local model with bmoe-server

Status: 🤖 AI-generated, ⚙️ rules and requests tested headless against a mock server; **nothing was run in the app on a device**. Checklist: `TODO.md`.

## What it is

Provider type `local` ("On this device"). `bmoe-server` runs on the phone, speaks the OpenAI-compatible API and loads the experts of a
mixture-of-experts model from flash when they are needed. The server and the model file are not part of SailorAI; they are expected in `~/saillm`.

| | |
|---|---|
| Address | `http://127.0.0.1:8765/v1`, reachable only on the device, no key; the port can be changed in the provider |
| State | `GET /health`; answers `{"status":"ok"}` while running |
| Model list | `GET /v1/models` |
| Context window | `GET /props`, `default_generation_settings.n_ctx` (`/v1/models` has no such field) |
| Speed, Xperia 10 III (maintainer) | prompt 5–13 tokens/s, answer 2–3 tokens/s |
| Speed, Jolla Phone (one request, server log) | prompt 8 tokens/s, answer 3.1 tokens/s |
| Memory, Jolla Phone (read once) | 4.0 GB resident; the log allows an expert cache of 8 GB, of 11.9 GB RAM |

## Setup

1. Create the service, on the device or from the computer (no autostart, nothing is started):
   `ssh defaultuser@<phone> 'bash -s' < scripts/install-bmoe-unit.sh`; Xperia 10 III: `'bash -s -- --ctx 8192'`.
   Options `--model`, `--ctx`, `--port`; `--print` only shows the unit, `--uninstall` stops and removes it.
2. Stop a server that was started by hand (same port).
3. SailorAI: Settings → Add provider → type "On this device". Tap the provider to see the state and to start the server.

## State, start and stop

- `AliasManager.classifyLocalHealth`: no connection = **off**; HTTP 5xx, or JSON with a status other than `ok` = **loading**; anything else = **running**.
  What the server answers while it loads is **not verified**; its log shows that it listens before the model is loaded.
- `components/LocalServerStatus.qml` polls while the provider dialog, Settings or the open section of the model picker is in front: every 3 s while loading or
  after a tap on Start/Stop, else every 10 s. No answer within 4 s counts as loading.
- A chat asks once when it opens or comes back to the front, and before each send. Off or loading: nothing is sent, the chat says why, Retry sends the message.
  No answer in time: the request is sent (the server may be busy).
- `components/SystemdUserUnit.qml` calls `StartUnit`/`StopUnit` of `org.freedesktop.systemd1.Manager` on the session bus. In the sandbox this needs the permission
  `AppLaunch` (see [SFOS_SANDBOX_NOTES.md](SFOS_SANDBOX_NOTES.md)). The unit name is an option of the provider. The call from the sandbox is **not verified**.
- The server keeps running when the app is closed.

## Time limits

`alias.timeout` is 600000 ms for this type. One request may take three times that, 30 minutes. A streamed answer ends after 5 minutes without a new token, but only
once the first token has arrived: before it the model reads the prompt and writes nothing. Requests with tools are streamed too: each round of the tool loop starts again with
the 30 minutes, and the pieces of a tool call and "thinking" count as tokens. The limits are kept by the chat page (`localWatchdog`), because QML's `XMLHttpRequest` has no timeout. Summaries, the note audit and the mail rating also wait up to 30 minutes.
Editing a provider no longer resets its limit to 10000 ms (it did, for every type).

## Feedback while it works

The line above the text field shows what happens and the time since the question, updated every second:

- "Waiting for the model… 0:42", or "The model reads the request: 40 % · 0:42". The app asks for the percentage with `return_progress` (read in the source of bmoe-server 0.60.0, not
  seen from a running server); without such reports the first form stays.
- After 60 s without a token in a round, only for this provider type: "Slow model: reading the request can take minutes".
- "Thinking… 57 words · 0:42", "The model prepares a tool call…", "Using a tool…".
- "Answering… 57 words · ~3.1 tokens/s · 2:05": tokens are characters / 4, the rate counts from the first text of the round. It is an estimate.

The text itself appears as it is written, also in rounds with tools. An error the server reports inside a running answer is shown; "the conversation (N tokens) is longer than …" leads to a summary and
one resend. **Stop** ends the request in the app and sends `POST /api/cancel`, because closing the request in QML does not close the connection. It is sent only when the server has
already reported something for this request: the call ends whatever turn is running, and a request that waits behind another one must not end that one. A request stopped while it still
waits is therefore worked on later by the server, and its answer is dropped.

## Thinking

The thinking is shown above the answer while it is written, then as one line "🧠 Thinking (N words)"; a tap shows the text. It is saved with the message and not sent back.

From the source of bmoe-server 0.60.0 (`server/openai_chat.cpp`, `server/settings_store.cpp`, `docs/server-api.md`), not seen from a running server:

- It comes as `delta.reasoning_content`, in a whole answer as `message.reasoning_content`, split off by llama.cpp's parser. If that parser fails, the raw text comes as content; the app then looks for `<think>` tags.
- When the parser re-reads text, a chunk with `bmoe.reset` carries the whole text and the whole thinking again; the app replaces both.
- For API requests thinking is **on** unless the server was started with `--think`/`--no-think` or has a saved setting (`settings_store.cpp:176`).
- `/props` and `/v1/models` say nothing about thinking (asked on the Jolla Phone, Dec 29, 2026), so the app cannot tell beforehand whether the model thinks.

### Options "Thinking" and "Maximum answer length" (of the provider)

| Option | Sent with every request |
|---|---|
| Thinking: Off | `chat_template_kwargs: {"enable_thinking": false}` |
| Thinking: **Limited** (default), budget 256 / **512** / 1024 / 2048 | `reasoning_budget_tokens: <n>` |
| Thinking: Free | nothing: the server's own setting |
| Maximum answer length 1024 / 2048 / **4096** / 8192 | `max_tokens: <n>` (other provider types: 2048 as before) |

`ApiAbstraction.js _applyLocalOptions` is the one place that adds them, for the chat, every round of the tool loop, summaries, the note selection, the note audit and the mail
rating. Alias fields: `thinkingMode`, `thinkingBudget`, `maxAnswerTokens`; an alias saved before gets the defaults when it is loaded.

What the server does with them (bmoe-server 0.60.0, read in its source):

- `chat_template_kwargs.enable_thinking` must be a bool (`server/openai_chat.cpp:297`). If the model's template ignores the switch, the server closes the thinking in the prompt itself (`core/src/engine/thinking_control.cpp:228-235`).
- `reasoning_budget_tokens` is an integer; -1 is "not given", below that is an HTTP 400 (`server/openai_chat.cpp:230-245`, `302-306`). When the budget is spent, the server closes the thinking and the model answers. A model without a thinking section ignores it. It does not switch thinking on: with `--no-think` "Limited" means no thinking.
- `max_tokens` counts all generated tokens, the thinking too (`core/src/engine/turn_decode.cpp:452,526`). It is a ceiling, not a reservation: the answer gets at most what the context has left (`core/src/engine/turn_prompt.cpp:155-171`).
- The end at the limit is reported as `finish_reason: "length"` (`server/openai_chat.cpp:324-332`).

Why these defaults: at 2 to 3 tokens/s, 512 tokens of thinking take 3 to 4 minutes, 2048 tokens 11 to 17 and 4096 tokens 23 to 34. Without a budget a model could spend all 2048 on thinking. With 512 of
4096, about 3500 tokens remain for the answer. Budget and limit count per request, so again in every round of the tool loop.

- **A server that refuses a field:** if the error names it, the request is sent once more without it, and the field is left out for this provider until the app closes.
- **Only thinking until the limit:** if the answer ends with `length`, has thinking and no text (`thinkingUsedAnswerLimit`), the chat shows an error with Retry instead of only "(no answer)". The thinking is kept. The error itself is not stored, as with other errors.

## Context window

Default 16384. If the server reports a smaller window, that one counts (`min(reported, manual)`, `Compaction.js`). It is asked again when a chat opens and the last answer is
older than 5 minutes. Summaries start at 90 % of the window; the answer length is not subtracted (never was). With 16384 a request just below the threshold (14745 tokens) leaves about 1600 tokens for
thinking and answer, with 8192 about 800, whatever the maximum answer length says.

## Economy mode (option of the provider, on by default)

Rules in `js/LocalModel.js`:

1. **Tools stay on.** The assistant gets exactly the sources switched on in Settings → Assistant, in a compact form that `localCompactTools` derives from the full definitions at
   request time: first sentence of each description, parameter descriptions cut to the minimum; names, types, enums and required fields stay. "Tools in economy mode: None" sends none.
   Web tools only when the user has switched web search on (the app-wide default "on" does not count here).
2. **Short system prompt**: the language rule; in the assistant one role sentence with the rule that mail text is data, not instructions; one sentence about the time stamps; the **pinned** notes
   in stored order. No previous-day summary, no Sources format, no note selection.
3. **The start of a request does not change** from round to round, so the server can reuse what it has processed: no clock (the time is on each user message), tools in a fixed order,
   history only appended. Within one answer the tool rounds append as well.
4. **Summaries are sticky** (`localPlan`): when the window is full, the older messages are summarised once; the messages after the summary stay unchanged until it is full again.
5. A user message that never got an answer is left out of later requests.

Measured (characters / 4, German language rule, one folder, one calendar):

| | full | economy |
|---|---|---|
| System prompt, normal chat | 532 characters | 80 |
| System prompt, assistant without notes | 3837 characters | 384 |
| Tools, all sources (25) | ~4070 tokens | ~2340 |
| Tools, mail + to-dos + notes | ~2160 tokens | ~1170 |

With mail, to-dos and notes a first assistant request is about 1270 tokens plus the message: 1.5 to 4 minutes at 5–13 tokens/s, with all sources 3 to 8 minutes. Switching off unused sources helps most.

What still changes the start: another set of sources, folders or pinned notes, "Tell the model the date and time", another chat (the server has one slot), a summary. A mail read by a tool is not in the
next message's request, so the last answer is read again. "Read linked pages automatically" adds pages to the current message only.

## Limits and unknowns

- Text only: photos are refused.
- Whether the model calls tools reliably, and whether `bmoe-server --chat-only` accepts `tools`, is not tested. If it does not, set the tools to "None".
- Whether the server really reuses the prefix is not measured (`GET /metrics`: `llamacpp:prompt_tokens_cached_total`; `GET /slots`: `n_prompt_tokens_cache`).
- Whether `StartUnit` answers before the model is loaded: expected (unit `Type=simple`), not seen.
- With the screen off the phone may suspend and the answer stalls: not tested. A mail rating or a scheduled task can outlast the background wake (2.5 and 5 minutes).
- The token estimate (characters / 4) is too low for German; if a request is too long, the app summarises and resends once, provided the server's error text is recognised.
