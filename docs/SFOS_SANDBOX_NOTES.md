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

- Notifications and background wake (Dec 21, 2026, 🤖, **not checked on the device**: the phone was unreachable during the
  work): `Nemo.Notifications` and the `Notifications` permission are reported as present in the base profile (maintainer's check);
  whether `Nemo.KeepAlive` `BackgroundJob` (`enabled`, `frequency`, `triggered`, `finished()`) may wake the app inside the sandbox (it needs MCE/iphb) is open. To check read-only:
  `grep -il "mce\|keepalive" /etc/sailjail/permissions/*.permission`, the `plugins.qmltypes` of `Nemo/KeepAlive` and
  `Nemo/Notifications`, and the app log ("background wake created", "background wake"). The app creates the activity with
  `Qt.createQmlObject` inside try/catch, so a refused module only disables the wake; no permission was added to the `.desktop` file.

## Starting and stopping user services (read on the Jolla Phone, Dec 29, 2026)

- `/etc/sailjail/permissions/AppLaunch.permission` ("Start and stop user services") contains `dbus-user.talk org.freedesktop.systemd1` and
  `dbus-user.broadcast org.freedesktop.systemd1=org.freedesktop.systemd1.*@/*`. `jolla-email.desktop` uses it too. SailorAI lists it since Dec 29, 2026 for the
  on-device model server; like every changed permission it needs a complete restart of the app.
- User units are in `~/.config/systemd/user`; the app cannot write there, so `scripts/install-bmoe-unit.sh` creates the unit from outside.
- `Nemo.DBus` 2.0 `DBusInterface`: `call(method, args, callback, errorCallback)` and `typedCall` (plugins.qmltypes); another app on the phone
  (Whisperfish) reads the error callback as `(error, message)`.
- **Not verified**: that `StartUnit`/`StopUnit` work from inside SailorAI's sandbox, and which error a missing permission gives.
- `ButtonLayout` does not exist in this device's Silica.

## QML limits found

- `XMLHttpRequest`: `PROPFIND` works **only with an XML body** (400 without; `POST` + `X-HTTP-Method-Override` gives 501).
- `Qt.labs.folderlistmodel` here has **no `status`** (rows are collected after a timer).
- `Nemo.Email`: the combined inbox lists **unread mails only**; `FolderListModel.standardFolderIndex()` cannot be called
  from QML ("Unknown method parameter type: EmailFolder::FolderType"); its `count` is undefined (use a `ListView` count);
  account-wide search with "@" returns the newest mails of all folders (was the inbox fallback until Dec 23, 2026; removed:
  the inbox is found through the `folderType` role, log `inbox index=0` for every account since Dec 20, 2026).
- A `Repeater` over a whole mail model may freeze the UI (suspected, not proven): rows are read through
  `ListView`s limited to 30 delegates, and the mail models exist only while mail access is on.
- QML cannot write files; `QML_XHR_ALLOW_FILE_WRITE` is an environment switch. The diagnostic log therefore uses a
  `LocalStorage` database.

## Mail drafts: what Nemo.Email offers (read Dec 23, 2026)

Read-only on the phone: `/usr/lib64/qt5/qml/Nemo/Email/plugins.qmltypes` (the plugin `libnemoemail.so` is a thin wrapper over
`libnemoemail-qt5.so.0`, which was not read) and the `.desktop` files of jolla-email. Behaviour from the public source of
nemo-qml-plugin-email (`src/emailmessage.cpp`, Apache 2.0), **not observed on the device**:
- `EmailMessage`: `accountId` is **read-only**; `from` (string) selects the account: the plugin compares the string exactly with the
  address (or name, or alias) of each enabled account and sets the account on a match, else only a warning. `to`, `cc`, `bcc`
  (QStringList), `subject`, `body`, `inReplyTo` (a Message-ID header string), `originalMessageId` (int, a stored mail id),
  `responseType` (enum `NoResponse 0, Reply 1, ReplyToAll 2, Forward 3, …`), `messageId`, `folderId`; methods `send()`, `saveDraft()`;
  signals `sendEnqueued`/`sendCompleted` (no "draft saved" signal).
- `saveDraft()` is synchronous: it builds the message and calls the mail store's add/update at once; the folder is the account's Drafts
  folder, or **local storage when the account has none** (only a warning). On success it exports the change to the account
  (`exportUpdates`) and emits `messageIdChanged`/`storedMessageChanged`. A reply is threaded by `originalMessageId` + `responseType =
  Reply`: `buildMessage()` then calls `setReplyReferences(original)`; `inReplyTo` is a separate header setter.
- `EmailAgent` (creatable): `draftsFolderId(accountId)`, `isAccountValid(accountId)`, `signatureForAccount(accountId)`,
  `exportUpdates(accountId)`, `respondToCalendarInvitation(messageId, CalendarInvitationResponse, subject)`.
  `EmailAccountListModel`: `emailAddressFromAccountId`, `displayNameFromAccountId`, `indexFromAccountId`.
- `mailto:` is handled by jolla-email through `/usr/share/applications/new-mail.desktop` (`MimeType=x-scheme-handler/mailto`, D-Bus
  `com.jolla.email.ui.mailto`); `jolla-email.desktop` itself has no MimeType. Whether the composer reads `subject`, `body` and `cc` and
  how long a body it takes is not known (jolla-email is closed source).
- The app uses this in `components/MailDraftWriter.qml` (refuses an account without a Drafts folder and a `from` that does not select the
  account, so no draft lands in local storage or in another account). `send()` is never called.

## Build, install, debug

- `scripts/build-rpm.sh` (rpmbuild + `lrelease6`, noarch, `rpm-out/noarch/`); install: `devel-su rpm -U --replacepkgs --force <rpm>`.
- Translations: `lupdate6 -locations none -recursive qml -ts translations/harbour-sailorAI{,-de,-fr,-fi}.ts` (lupdate-qt5 is not
  installed on the dev machine; check the "unfinished" gate afterwards).
- Diagnostic log: Settings → "Write log file" (`components/LogFile.qml`, database `SailorAILog` in the app's
  `QML/OfflineStorage/Databases`); read with `scripts/read-device-log.sh [lines] [user@host]`. `js/DebugLogger.js` has a
  sink per scope (QML import and the copy included into `LLMApi.js`), both set in `harbour-sailorAI.qml`. The
  `api-abstraction-layer/src/js/DebugLogger.js` copy differs and does not get the sink.

## Notifications and background wake: facts read from the phone (Dec 21, 2026)

- `Nemo.Notifications`: `Notification` has `category`, `appName`, `urgency`, `previewSummary`, `previewBody`, `remoteActions` (QVariantList), `publish()`, `close()` (plugins.qmltypes). The base sandbox profile includes `Notifications.permission` (talks to org.freedesktop.Notifications).
- `Nemo.KeepAlive` exports **`BackgroundJob`** 1.1/1.2 (C++ `DeclarativeBackgroundJob`: `enabled`, `running`, `frequency` enum from ThirtySeconds to TwentyFourHours, `minimumWait`, `maximumWait`, `triggered` signal, `begin()`, `finished()`), plus `KeepAlive` and `DisplayBlanking`; there is no `BackgroundActivity` type on this device.
- The base profile allows the system bus `com.nokia.mce` (`dbus-system.talk`). Whether a BackgroundJob wake really fires inside the sandbox with the screen off has not been observed.

