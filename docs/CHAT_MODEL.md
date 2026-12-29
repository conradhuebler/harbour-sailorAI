# Chats, messages, branches and variants

Status: 🤖 AI-generated, ⚙️ machine-tested on the desktop (Qt 6.12 in the test suite, once also Qt 5.15) and on a copy of the maintainer's
database (counts below). **Nothing ran on the device**: menus, the variant switcher and the lines in the bubble were never looked at.
Checklist in [TODO.md](../TODO.md). Maintainer decision "C" of Dec 29, 2026.

## The model

A message is a row of its own (`messages`). A chat is a list of messages, held by the table `chat_messages`:

| Column | Meaning |
|---|---|
| `conversation_id` | the chat |
| `position` | place in the chat (integer, gaps allowed) |
| `message_id` | the message |
| `active` | 1 = shown. Several rows at one position are **variants** of one answer; exactly one is active |

**A chat = its rows with `active = 1`, ordered by `position`.** A message may be in several chats. `messages.conversation_id` is only the
chat a message was written in; it is still written so that an older version of the app can read it, and no query decides by it which
messages a chat has. All SQL for this is in `components/SimpleDatabase.qml`.

More columns: `conversations.fork_of_conversation` / `fork_at_message` (NULL = no branch), `messages.partial` (0 complete, 1 being written,
2 interrupted).

## Conversion of an existing database

At every start `convertLooseMessages()` looks for messages that are in no chat although their conversation exists. For a chat without
links they get the positions 1..n in the order of their ids. Nothing is deleted or changed in `messages`.

- One chat is converted by one SQL statement: completely or not at all. A failure is logged, the other chats are converted, and the chat is
  tried again when it is opened and at the next start. Until then it is read by `messages.conversation_id`, as before.
- A second start finds nothing to do. What an older version of the app wrote after the conversion is taken over at the next start; a chat
  with only some links is completed in the order of writing.
- A new message whose link cannot be written is stored without it, never dropped.
- Measured on a copy of the maintainer's database (Dec 29, 2026): 36 chats and 276 messages before and after, 276 links, 0 chats that load
  differently, 3 ms on the desktop; 10 000 messages in 200 chats: about 50 ms. The time on the phone was not measured.

**Transactions.** An exception inside LocalStorage's `transaction()` does not undo the statements before it (measured: Qt 5.15 and 6.12
commit them). Writes of several statements here go through `_atomic()`, which uses a savepoint.

**Going back to an older version** keeps old chats readable, but it shows a branch without the shared messages and all variants one after
another, and deleting a chat there also deletes the messages its branches share.

## Branch from here

Long press on a user or bot message. A new chat gets links to the active messages up to and including that one; no message is copied.
Its name is "<name> (branch)". It opens at once with the chat's current model; "Branch of <name>" under the header opens the origin
at that message (hidden when the origin is deleted).

- A branch is always a **normal chat**, also of an assistant day or a task run: there is one assistant conversation per day and a run belongs to its
  task. So a branch of an assistant day has no calendar, mail, note or to-do tools.
- Folder access is not carried over (a new chat starts without it). The compaction summary goes along when the last message it covers is in the branch.
- A branch at a user message ends with a question: "Generate answer" in its menu asks for the answer.
- The answer that is being written cannot be branched at; earlier messages can meanwhile.

## Regenerate and variants

"Regenerate" in the menu of a bot message sends the question before it again, with its photos, the history before it and the chat's
**current** model.

- **The last message of the chat:** the new answer is written into the same bubble and becomes another variant. The old text stays until the new
  answer begins, and comes back if nothing arrives (Stop, error). Error bubbles below it are not messages and are removed.
- **An older answer:** the chat is branched off at the question and answered there ("Regenerated in a new chat"); this chat is unchanged. Not
  offered in an assistant day, because the branch would lack the assistant's tools.
- **Retry** under an error whose attempt left some text (or after a failed Regenerate) adds a variant instead of a second answer.
- **Switching** with "‹ 2/3 ›" at the end of the chat changes the active variant. In an older answer the arrows only change the view, because
  the later messages belong to the variant they followed. Export, search, history and counts use the active variant.
- Tools run again: in the assistant a regenerated answer may add a to-do or, without "Ask before changing the calendar", an event a second time.

## Viewing a variant of an older answer

Maintainer decision "A" of Dec 30, 2026.

- The arrows of an answer that is not the last message show another variant in its bubble: text, thinking, "via …", time and the proposal cards of
  that variant. Below it: "Viewing variant 2 of 3 — the chat continues with variant 1".
- Nothing is stored and `active` does not change. The view belongs to the open page (`ChatPage.viewedVariants`, rules in `js/VariantView.js`) and ends when the
  chat is left or loaded again, or when the answer becomes the last message. `chatModel` keeps the active variants, so the next request is unaffected.
- Copy and Share take the variant shown. "Regenerate", "Branch from here" and "Delete" act as without a view: on the active variant, Delete on all.
- **"Continue from this variant"** (menu, only while another variant is viewed) makes a branch: the active messages before the answer, then this variant as the
  active and only one at its position (`branchWithVariant`). The origin keeps its active variant and its later messages. A compaction
  summary that already covers the answer is not taken along, because it was made from the active variant.
- A tap on "Branch of …" or on an origin line in "To review" scrolls to the bubble, which shows the active variant.

## Menu of a message

Long press opens Silica's `ListItem` menu below the message (`menu:` in the delegate of `ChatPage.qml`): a line that says what it belongs to, Copy, Share,
Regenerate / Generate answer, Continue from this variant, Branch from here, a separator, Delete. The bubble gets a border while it is open, and an answer that
grows meanwhile does not move the list. Retry stays a button under the error bubble.

## Deleting

- **A message:** its position goes from this chat only, with all variants. A row of `messages` is deleted when no chat has it any more.
- **A chat:** its links go; messages that a branch or the origin still has stay. Proposal cards of such messages move to the oldest chat that
  has the message, the other cards of the chat are deleted as before.
- There is no undo.

## Answers being written

`components/PartialSaver.qml` stores an answer while it streams: after 3 s the message is inserted with `partial = 1` and linked, then
updated at most every 3 s and at the end of a tool round (not if the last write was less than 3 s ago; then the timer does it). The end,
Stop or an error completes the same row (`partial = 0`). An answer that comes to nothing takes its row back.

- At the start of the app, and when a chat opens that no page is answering, `partial = 1` becomes 2: the bubble says "Interrupted:
  the app ended while this answer was written". At most about 3 s of text are lost; providers without streaming have nothing to store.
- An interrupted answer is a normal message from then on: it is part of the history sent to the model, and of search and export. Regenerate or delete it if
  it should not be.
- While `partial = 1` it is not in `chat_list` counts, `chat_search` and `chat_read`.
- Not resumed: the request itself is gone with the app.

## Order for the compaction

`summary_upto` is a message id. Whether a message is behind it is decided by the position in this chat (`positionOf`), not by comparing
ids. If that message was deleted, the last one written before it counts.

## Tests

`tests/qml/chat_model_test.qml` (database) and `tests/qml/chat_branch_test.qml` (functions cut out of `ChatPage.qml`, `PartialSaver.qml`).

## Not built

Merging branches, a tree view or an overview of the branches of a chat, undo of a delete, changing the active variant in the middle of a chat,
editing a question, a branch as an assistant day.
