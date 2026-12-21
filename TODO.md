# TODO (open items)

- Mail: confirm the inbox lookup through the `folderType` role (log should show `inbox index` >= 0 instead of the search
  fallback); then drop the "@" fallback or keep it only as a fallback.
- Mail: `mail_accounts` still prints an internal state string per account (diagnostic); remove once the inbox lookup works.
- Calendar/folders/mail calls are shown as plain `📁` lines in the chat; fold them like the web-tool log (`MarkdownRenderer.js`).
- Test `calendar_create` and `folder_write` on the device (with an unimportant event/file) before relying on them.
- Check which permissions are really needed (`Accounts`, `Downloads`) and remove the unnecessary ones.
- Decide about `plugin/accounts` (untracked C++ QML plugin for the Sailfish accounts): revive or delete.
- `api-abstraction-layer/src/js/DebugLogger.js` differs from `qml/js/DebugLogger.js` and has no sink; unify.
- Harbour store: `Privileged` is probably not allowed there; the app is private (decision Dec 20, 2026).
- Contacts as a source; mail body search; attachments (not started).
