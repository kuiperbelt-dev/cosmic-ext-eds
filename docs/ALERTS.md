# cosmic-ext-alerts: the one notifier for calendar and task alarms

One small service shows the alarms of every EDS calendar and task list as COSMIC notifications, for
Calendar and Listastic alike. It replaces EDS's own `evolution-alarm-notify` so that each alarm
alerts exactly once. This file records how it is built. EDS source references are to evolution-data-server
3.56.2.

## How the service gets alarms: libecal's EReminderWatcher

**Chosen: `EReminderWatcher` from libecal, called through hand-written C declarations
(`cosmic-ext-alerts/src/ffi.rs`).** The other option, EDS's D-Bus calendar views plus our own trigger
math, was rejected. Reasons, from the EDS source:

- **Snooze and dismiss state is shared only through the watcher's own formats.** The watcher keeps
  shown-but-not-dismissed reminders in the GSettings key `reminders-past` and snoozed ones in
  `reminders-snoozed` (`src/calendar/libecal/e-reminder-watcher.c`, `e_reminder_watcher_save_past`,
  `e_reminder_watcher_save_snoozed`). Each entry is `e_reminder_data_to_string`: source UID, alarm
  UID and RID, three times, then the whole component. The function is static, not API. Evolution's
  reminders window and evolution-alarm-notify read these keys and react to changes
  (`e_reminder_watcher_reminders_snoozed_changed_cb`). Writing them from our own code would copy a
  private format.
- **"Already notified" lives in each source.** After an alarm fires the watcher stores its time in the
  source's Alarms extension as `last-notified` (`client_set_last_notification_time`). Views start at
  that time plus one second (`client_data_start_view`), and alarms at or before it are skipped
  (`e_reminder_watcher_objects_changed_thread`). This is what makes "past-due alarms shown once after a
  restart" work, for every EDS client at once.
- **Alarm times are not simple.** The watcher uses `e_cal_util_generate_alarms_for_uid_sync`:
  recurrences, detached instances, triggers related to the end, absolute triggers, the "remind for
  every event" default (`defall-reminder-*`), and alarms marked `ACKNOWLEDGED`.
  A second copy of that math would drift from EDS's and alert at different times than
  Evolution does.
- **Dismiss writes to the calendar.** `e_reminder_watcher_dismiss_sync` calls
  `e_cal_client_discard_alarm_sync`, which some backends use to clear the alarm on the server.
- **`IncludeMe`** (a calendar's "no reminders" switch) is honored inside the watcher
  (`e_reminder_watcher_filter_source_cb`), so we honor it for free.

**Why hand-written declarations.** The distribution installs libecal and libedataserver
(`libecal-2.0.so.3`, `libedataserver-1.2.so.27`) but no headers, `.pc` files or GObject
introspection typelib for them without the development packages. The service needs about 30 functions; they are declared by
hand from `e-reminder-watcher.h` and linked by their runtime names (`build.rs`). The service is a Rust
binary with GLib, libecal and libedataserver as its only C dependencies.

## Threads

- **EDS thread** (`src/eds.rs`): runs GLib's default main loop. Owns the source registry, the watcher
  and the GSettings object; every GLib and EDS call happens here. The control thread sends it
  `Enable`, `Snooze`, `Dismiss` (from a card's action or an app's call) and `Restore`, waking the loop with `g_main_context_invoke`. SIGTERM and SIGINT
  end the loop (`g_unix_signal_add`).
- **Control thread** (`src/main.rs`): decides who alerts, turns triggered reminders into cards, posts
  them on the session bus, and maps card actions back to reminders.
- **Bus threads** (`src/bus.rs`): forward the notification daemon's signals and owner changes, take the apps' calls
  and answer them, or refuse them when their time is up (`src/asker.rs`).

Snooze and dismiss look the reminder up by identity (source, UID, RID, alarm UID) in the watcher's
`dup_past` and `dup_snoozed` lists, the same comparison `e_reminder_watcher_find` makes, without the
trigger time.

**A task is snoozed as one.** A task moved while it was snoozed is in both lists once its new due time comes, with
two times and often two RIDs (for an alarm relative to the due time the RID is that time). A snooze keeps the one
shown last and removes the others of the task, whichever alarm they are for (`eds/held.rs`, `snooze_matching`).
They are removed with a canceled `GCancellable`, so the calendar is not told: its alarm is that of the new due time.

**Commands that arrive while the service starts wait.** A new watcher reads `reminders-snoozed` in an idle
callback (`e_reminder_watcher_construct_idle_cb`). Before that `dup_snoozed` is empty, and a snooze would
overwrite the stored list with its own reminder alone. The EDS thread holds each snooze and dismiss and carries
them out, in order, in an idle callback of its own that runs right after the watcher's. They also wait while
evolution-alarm-notify is being stopped and while the source registry cannot be reached (`Alerting::Soon`).
An app's call waits 4 s at most, then gets an error and is not carried out later.

**An app is answered on time while the EDS thread is stuck.** libecal starts and stops a view with a D-Bus call that
blocks (`e_cal_client_view_start` in `client_data_view_created_cb`, `e_cal_client_view_stop` in
`client_data_free_view`), from the main loop, so on the EDS thread. A calendar factory that does not answer holds the
thread up for 25 s for each calendar: at the start, at midnight, when a calendar is removed and when alerting is
turned off. So the time limit of a call is kept in the bus thread (`src/asker.rs`), not on the EDS thread:
- Each step of a call (kept reminders, EDS's lists, a dropped task) first claims the call. Once the time is up no
  step can claim it, so what was refused is not carried out later.
- A step under way at that moment is finished and counted.
- What is picked on a card has no time limit and is carried out when the thread goes on.

**A dismissal waits for its calendar to open.** `e_reminder_watcher_dismiss_sync` opens a calendar that is not
open yet with the watcher's lock held, up to 30 s with a slow server, and meanwhile no reminder is shown. So the
service answers, hides the reminder and passes the dismissal on once the watcher has the calendar open. After
45 s, when it stops alerting and at SIGTERM, it dismisses with a canceled `GCancellable` instead: the shared lists
change, the calendar is not told.

**A dismissal is kept from the calendar when it would send files.** EDS notes a dismissal in a CalDAV calendar by
sending the whole entry, and puts the content of any file in that a `file://` attachment links to
(`eds-calendar/src/attach.rs`). So the service reads all parts of the entry first (`eds/held.rs`, `ask_parts`). When one
links to a file that is not EDS's own copy, or they cannot be read, the canceled `GCancellable` is used here too.

**A reminder dealt with is not shown.** The watcher reports a due reminder a moment after it fell due. One dismissed
or snoozed in between is left out of the card (`State::handled`).

**What EDS has dropped can still be snoozed.** `e_reminder_watcher_cleanup_past_reminders` runs at each start and
each midnight and drops from `reminders-past` what started more than `reminders-past-days` (7) days ago. A task with
only a due date and an alarm at a fixed time (`TRIGGER;VALUE=DATE-TIME`) has the start -1, so it goes at the first
of these. An alarm relative to the due time, as Listastic writes it, takes the due time as its start and stays 7 days.
- The control thread remembers each task reminder shown (`Book::note_shown`): list, UID, RID, alarm UID, the `DUE`
  text and the occurrence's times, no title, for 30 days or until it is dismissed. At each start it adds what
  `reminders-past` held before the watcher's cleanup.
- After each snooze or dismissal the EDS thread reports which tasks it found (`Report::Carried`). For the others a
  dismissal forgets what is remembered, and a snooze sends `Command::Restore`.
- `lookup.rs` then reads the task from its list. If it is open and its `DUE` is the same, it goes into EDS's own
  snoozed list. EDS keeps, times and returns it from there, so it cannot come twice and other EDS clients see it.
- An app's call gets 0 for a task that is finished, gone or moved, and the error when its list does not answer in time.

**A snooze that ends is checked.** EDS keeps the task as it was when it was snoozed. `lookup::show` reads it again:
one finished, removed or moved since is dropped without a card, and a new title is shown. A list that does not answer
within 5 s does not hold the card back. Events are not checked.

## Reminder times kept on this computer (`src/kept.rs`, `src/kept_watch.rs`)

Google Tasks stores no time, repeat or notify time. Listastic and Calendar keep them in Listastic's
`eds-extras.txt` (in `LISTASTIC_DATA_DIR`'s parent, else the app's folder under the XDG data home), so EDS has no
alarm for them. This service times them itself.

- **Which lists:** enabled task lists whose backend stores no notify time (`Caps::for_backend`, so Google's).
  `[Alarms] IncludeMe` is not read: EDS's Google module writes `false` into every task list it adds, and a kept notify
  time is one the user set in our apps. A list that stores notify is never read here, and in a list that does not, a
  task with a `VALARM` of its own is left to EDS's watcher.
- **Which tasks:** open ones with a due date and a kept notify time, and the entry of each followed series.
  `reminders-core` (`vendor/`, see `tools/sync-reminders.sh`) applies the kept fields and the series exactly as the
  apps show them: an open copy from the server takes the entry's place, with the series' time and reminder.
- **When:** the kept time, or the start of the day for a date alone, less the notify time. Whole days are calendar
  days at the same time of day (the `-P1D` other lists get); hours and minutes are elapsed time.
- **Changes:** EDS views of those lists, the registry's signals and inotify on the folder of the file. The lists
  are read again 3 s after a change, as a program writes the file before the task. Nothing polls; alarm times are
  timers, checked again every 30 s with the settings, so one that passed during sleep shows within that.
- **A new UID:** a reminder made while EDS was offline gets the server's UID later. On each full reading of a list
  that stores no repeat, `reminders_core::waiting::follow` moves what is kept to the new UID, as Listastic does.
- **State:** `$XDG_STATE_HOME/cosmic-ext-alerts/kept` holds, for each list, the newest alarm shown, and the shown
  and snoozed reminders (and the shown reminders of EDS's, see above). EDS's formats for these are private, so
  Evolution does not see these reminders. As for other alarms: an alarm at or before the newest one shown of its list never fires, a list seen for the first time
  starts at local midnight, and an alarm missed while off is shown once unless the task was due before today.
  Snooze and dismiss are forgotten when the task is finished, removed or due at another time.
- Cards, their actions and the `Snooze` and `Dismiss` calls are those of any task. Nothing is written to a list.
  The service writes the file of kept fields, and `eds-extras.waiting` beside it, only through `waiting::follow`. With Evolution chosen as the alerter these reminders do not show at all.

## Listastic's exchange with Google Drive (`src/sync_extras.rs`)

Listastic exchanges the kept fields with a file in the person's Google Drive. So that it happens while its window is
closed, this service runs `cosmic-ext-listastic --sync-extras`, which exchanges once and ends. It does not look for a
window: each exchange holds a lock, so a run beside an open window waits its turn. The service itself has no network
code, sign-in or keyring access.

- **Only when connected:** `eds-extras-shared.json` is beside the extras. Without it nothing is started or logged.
- **When:** 60 s after the service starts, 5 s after the extras changed, 5 s after a task list it follows changed (see
  above), after sleep, and every 10 minutes. Changes close together are one run. Who alerts does not matter, but the lists are followed only while
  this service does.
- **Sleep** is seen at the 30 s check, as the boot clock having moved ahead of the monotonic clock.
- **One at a time:** what happens during a run leads to one more after it. A run writes the extras itself, so a change
  of the file counts only when its content differs from what the last run started with.
- **Ending:** a program that is not installed is passed over. A run that fails is logged once until one succeeds, and
  one still going after 4 minutes is stopped; that is longer than the program waits for EDS, and a run that waits for an
  exchange of an open window counts from its start.

## A signed-out account

The service follows the online accounts with `eds_calendar::health`. When one has needed a new sign-in
for 10 seconds, it posts one card, "Google needs you to sign in again"; a click opens Online Accounts
(`gnome-online-accounts-gtk`). The accounts told about are listed by source UID in
`$XDG_STATE_HOME/cosmic-ext-alerts/signed-out`, so a restart does not repeat the card. An account leaves
the list when it has worked for two minutes, or is gone: at a login Online Accounts calls every account fine
until it has checked them. Out of reach and other errors get no card.

## What the apps can call

An app's own window (Listastic's Due window) acts on reminders without a card. The service owns the
snooze and dismiss state, so the app asks it.

- Bus name `dev.kuiperbelt.Alerts`, object `/dev/kuiperbelt/Alerts`, interface `dev.kuiperbelt.Alerts1`.
- The releases up to 0.1.0 use `io.github.prestonbrown.cosmic_ext_alerts`, object
  `/io/github/prestonbrown/cosmic_ext_alerts`, interface `io.github.prestonbrown.CosmicExtAlerts1`. The
  service answers there too, and the apps try the current address first (`eds_calendar::alerts::ADDRESSES`).
- `Snooze(a(ss) tasks, x until) -> u`: tasks are (source UID, task or event UID); `until` is Unix
  seconds. Every reminder held in `reminders-past` or `reminders-snoozed` with that source and UID,
  whatever its alarm or recurrence ID, is snoozed until then; a task comes back once.
- `Dismiss(a(ss) tasks) -> u`: the same match, dismissed.
- `Snoozed() -> a(ssx)`: the snoozed tasks, as (source UID, task UID, when it returns in Unix seconds).
  A service too old for it answers with an unknown method, and apps then show nothing about snoozes.
- Both return how many reminders matched; a snoozed task counts once. 0 means nothing is held for those tasks, the
  task has changed since it was shown, or this service is not the one alerting. The error `Failed` means the
  reminders or the task could not be read within 4 s; nothing was done.
- A call may start the service. It is answered after the service has decided who alerts and has read what the
  last run held. A call without tasks is answered as soon as it has decided.
- Other reminders on a shared card are not touched, and their alarms stay as they were.

## What gets a card (`src/reminder.rs`)

The same rules as `e_alarm_notify_process` in `evolution-alarm-notify`:
- A completed task is dropped (dismissed) unless `notify-completed-tasks` is on.
- Email alarms and alarms with no or an unknown ACTION are dropped. Display, audio and procedure
  alarms get a card; a procedure alarm never runs its program.
- An occurrence that ended before today, whose alarm was also due before today, is dropped unless
  it comes back from a snooze or `notify-past-events` is on. EDS compares the trigger's own reference
  time; we compare the occurrence's end, which shows a little more, never less.

## Cards (`src/cards.rs`, `src/bus.rs`)

- An event gets its own card: title; time span and place.
- Tasks due in the same minute share one card ("2 reminders due", up to three titles).
- Actions: `default` (Open) first, then `snooze-N` for each snooze choice, then `dismiss`. COSMIC's
  popup draws no buttons and a click runs the first action, so a stray click only opens the app; it
  never dismisses or completes anything.
- `expire_timeout` is -1: about 3 s on screen, then the daemon's history, still clickable. An expired
  card (close reason 1) is kept so its click still works; reasons 2, 3 and 4 end it. A card that is
  closed without an action leaves the reminder in `reminders-past`, as Evolution's window shows it.
- Ids belong to one daemon run. Signals count only from the current owner of
  `org.freedesktop.Notifications`, and every card is forgotten when the owner changes.
- A reminder already on a card replaces that card (`replaces_id`) when the card holds nothing else;
  otherwise it gets a new card and leaves the old one.
- With no daemon on the bus, cards wait (64 at most) and are posted when one appears.
- Hint `desktop-entry` is the app's ID; the app name is "Calendar" or "Listastic".

**Open** starts the app with arguments the apps must accept:
- `cosmic-ext-calendar --show-event SOURCE UID RID START` (RID may be empty; START is the occurrence
  start in UTC, `2027-03-11T15:00:00Z`).
- `cosmic-ext-listastic --show-due SOURCE UID [SOURCE UID]...`: the Due window for those tasks.

## Exactly one notifier (`src/handoff.rs`)

Inputs: the `alerter` setting, the user autostart file
`~/.config/autostart/org.gnome.Evolution-alarm-notify.desktop` (missing, ours, someone else's that
turns EDS's notifier off, someone else's that leaves it on), whether this service wrote that file
before (`~/.local/state/cosmic-ext-alerts/override-written`), and whether
`org.gnome.Evolution-alarm-notify` is on the bus.

| Alerter | Override file | Result |
|---|---|---|
| COSMIC | missing, never written | write it, stop EDS's notifier, alert |
| COSMIC | ours, or a foreign one that turns it off | alert; stop EDS's notifier if it runs |
| COSMIC | missing after we wrote it, or a foreign one that starts it | leave it; write the `ask` file; alert only while EDS's notifier is not running |
| Evolution | ours | remove it; do not alert |
| Evolution | anything else | touch nothing; do not alert |

- The override's `Exec` is `sh -c "case \\$XDG_CURRENT_DESKTOP in *COSMIC*) command -v cosmic-ext-alerts
  >/dev/null && exit 0;; esac; exec /usr/libexec/evolution-data-server/evolution-alarm-notify"`. On
  GNOME, KDE or any other desktop it starts EDS's notifier as before; on COSMIC it does so only when this
  service is not installed, so removing our package brings EDS's notifier back at the next login. A unit
  test splits the line with GLib's own key file and shell parsers and runs it for each case.
- **COSMIC only.** The service exits at once, touching nothing, unless `XDG_CURRENT_DESKTOP` names
  COSMIC. The systemd unit has `ConditionEnvironment=XDG_CURRENT_DESKTOP=COSMIC` and no `[Install]`
  section; it is started by the COSMIC-only autostart file or by D-Bus activation.
- Stopping: the PID of the name's owner comes from the bus; the process must be named
  `evolution-alarm-notify` (`/proc/PID/comm`), then gets SIGTERM, which it handles
  (`handle_term_signal`). The service starts alerting only once the name is gone. It stops it at most
  once per run; if it comes back, the service stays quiet beside it and writes the `ask` file while it runs.
  A change of the `alerter` setting starts that count over.
- "Do not alert" means no watcher at all. The watcher's `set_timers_enabled(FALSE)` does not cancel a
  timer already scheduled or the views already open, so it cannot switch alerting off at run time.
- The decision runs at start, when EDS's notifier appears or leaves, and every 30 s (settings changes).
- Only one copy of the service runs: it takes the old bus name, then the current one, each with DoNotQueue,
  and a copy that gets either refused exits with status 0. A copy of an earlier release takes only the old
  name, so there is one service whichever releases meet.

### What the apps do

- Settings, in cosmic-config's layout (version 1). The apps write `alerter` under both of the service's IDs,
  and whoever reads takes the file written last (`eds_calendar::alerts::read_setting`):
  `alerter` = `Cosmic` | `Evolution`; `snooze_minutes` = list of minutes, default `[10]`, at
  most four. Times follow the COSMIC clock applet's `military_time`, or the region of the locale without it.
- COSMIC is the default, and Calendar never asks. Its settings say who alerts (`eds_calendar::alerts::status`).
  Saving COSMIC deletes `override-written`, so the service writes the override again.
- `~/.local/state/cosmic-ext-alerts/ask` present: the override was removed or replaced by hand, or the
  notifier came back after being stopped. The apps' settings say so while Evolution's notifier runs.
- Choosing Evolution (`eds_calendar::alerts::choose`) saves the setting, then starts
  evolution-alarm-notify (`start_evolution`) and waits for its bus name. It runs in a transient unit of the
  user's systemd, or as a child without one: its autostart unit is generated at login from our override,
  which starts nothing on COSMIC, and it has no D-Bus activation file. When it has not taken its name in
  time, what was started is stopped and the setting goes back to what it was.
- An open app asks again every 30 s while its settings show, while alerts are off, and whenever Evolution is
  the saved choice (`Files::keeps_checking`).
- Starting the service: nothing when either bus name is taken, else `StartServiceByName` with the current
  name and then the old one, which starts the systemd unit through a D-Bus activation file.

## Packaging (`cosmic-ext-alerts/res/`)

- `cosmic-ext-alerts.service`: systemd user unit, `Type=dbus`, `Restart=on-failure`,
  `ConditionEnvironment=XDG_CURRENT_DESKTOP=COSMIC`, no `[Install]`.
- `dev.kuiperbelt.Alerts.service` and `io.github.prestonbrown.cosmic_ext_alerts.service`: D-Bus activation,
  `SystemdService=` the unit.
- `dev.kuiperbelt.Alerts.desktop`: XDG autostart with `OnlyShowIn=COSMIC;` that runs
  `cosmic-ext-alerts at-login`. That starts the unit, unless the user turned the item off with a file of the
  old name, which it gives the new one.
- `org.gnome.Evolution-alarm-notify.desktop`: a reference copy of the override the service writes
  (a unit test keeps the two identical).

## EDS behaviors to know

- On the very first run for a calendar (no `last-notified` yet), alarms since local midnight fire.
- An alarm added with a trigger time before its calendar's `last-notified` never fires.
- `reminders-past` is trimmed by EDS after `reminders-past-days` days, tasks without a start sooner (see "What EDS
  has dropped can still be snoozed"). Snoozed reminders are kept.

## Tests

- `cargo test -p cosmic-ext-alerts`: card actions and repeats, the reminder filter, kept reminder
  times, sign-out cards, the override decision table and its files (temp folders only).
- `tools/test-eds.sh test-alerts`: the real binary against a private EDS and a fake notification
  daemon on the rig's private bus, with GSettings in a keyfile inside the rig (so state survives a
  restart, as dconf does): past-due shown once and not after a restart; a dismissed alarm does not
  return; a changed task; a snooze across a restart and before the lists are read; `Snooze` and
  `Dismiss` for one task of a shared card; a second copy; Evolution chosen; a stand-in
  evolution-alarm-notify replaced by the override; sign-out cards; tasks EDS has dropped
  (`rig_alerts/forgotten.rs`); the earlier service's names (`rig_alerts/ids.rs`); kept reminder times
  and a followed series, with one of the rig's local lists standing in for a Google list
  (`COSMIC_EXT_ALERTS_NO_NOTIFY`, only in a build with the `rig` feature).
