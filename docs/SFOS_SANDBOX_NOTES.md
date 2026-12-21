# Sailfish OS notes: sandbox, permissions, QML limits (SFOS 5.2.0.22, aarch64)

Measured on the maintainer's device during Dec 20-21, 2026. 🤖 AI-recorded; the cause statements are the maintainer's
device behaviour, not documented Jolla behaviour.

## Sandbox and permissions

- Desktop `Permissions=Internet;WebView;Camera;Pictures;Documents;Downloads;RemovableMedia;Accounts;Calendar;Email;Privileged`
  with `OrganizationName=harbour`. `Sandboxing=Disabled` was never needed (an old install had failed to start).
- `Calendar`, `Accounts`, `Contacts` mount `~/.local/share/system/privileged/<X>`, but the data is unreadable (0 events,
  0 accounts, no error) unless the desktop file also lists **`Privileged`** (jolla-calendar and jolla-email do). Compare
  with `sailjail -D -p <name>.desktop -- <binary>` and `grep ^Gid /proc/<pid>/status` (native calendar: Gid 995).
- Reading mail with `Nemo.Email` needed `Email` **and `Accounts`** (+ `Privileged`); without `Accounts` 0 accounts.
- Whether `Privileged` is accepted for Harbour store apps is unknown; the app is distributed privately (decision Dec 20, 2026).
- Changed permissions take effect only after the app was closed completely (invoker keeps the process).
- Apps cannot read `signond` secrets from QML; the C++ plugin `plugin/accounts` (libaccounts/signon) was built but is unused.

## QML limits found

- `XMLHttpRequest`: `PROPFIND` works **only with an XML body** (400 without; `POST` + `X-HTTP-Method-Override` gives 501).
- `Qt.labs.folderlistmodel` here has **no `status`** (rows are collected after a timer).
- `Nemo.Email`: the combined inbox lists **unread mails only**; `FolderListModel.standardFolderIndex()` cannot be called
  from QML ("Unknown method parameter type: EmailFolder::FolderType"); its `count` is undefined (use a `ListView` count);
  account-wide search with "@" returns the newest mails of all folders (used as the inbox fallback).
- A `Repeater` over a whole mail model may freeze the UI (suspected, not proven): rows are read through
  `ListView`s limited to 30 delegates, and the mail models exist only while mail access is on.
- QML cannot write files; `QML_XHR_ALLOW_FILE_WRITE` is an environment switch. The diagnostic log therefore uses a
  `LocalStorage` database.

## Build, install, debug

- `scripts/build-rpm.sh` (rpmbuild + `lrelease6`, noarch, `rpm-out/noarch/`); install: `devel-su rpm -U --replacepkgs --force <rpm>`.
- Translations: `lupdate6 -locations none -recursive qml -ts translations/harbour-sailorAI{,-de,-fr,-fi}.ts` (lupdate-qt5 is not
  installed on the dev machine; check the "unfinished" gate afterwards).
- Diagnostic log: Settings → "Write log file" (`components/LogFile.qml`, database `SailorAILog` in the app's
  `QML/OfflineStorage/Databases`); read with `scripts/read-device-log.sh [lines] [user@host]`. `js/DebugLogger.js` has a
  sink per scope (QML import and the copy included into `LLMApi.js`), both set in `harbour-sailorAI.qml`. The
  `api-abstraction-layer/src/js/DebugLogger.js` copy differs and does not get the sink.
