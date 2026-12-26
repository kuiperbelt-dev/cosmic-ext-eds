# cosmic-ext-eds

The Evolution Data Server code shared by [Listastic](https://github.com/prestonbrown/cosmic-ext-listastic)
and a Calendar app that is not released yet, and the alert service both use.

## cosmic-ext-alerts

A background service that shows the alarms of your calendars and task lists as COSMIC notifications.

- A click on a task's notification opens it in Listastic. Events open in Calendar, once that is released.
- Snooze or dismiss from the notification. Evolution sees the same.
- On COSMIC it takes the place of Evolution's alarm notifier, so each alarm shows once.
- On other desktops it does nothing.

### Install

Download the `.deb` from [Releases](https://github.com/prestonbrown/cosmic-ext-eds/releases) (the
[Listastic releases](https://github.com/prestonbrown/cosmic-ext-listastic/releases) carry it too), then:

```sh
sudo apt install ./cosmic-ext-alerts_0.1.0_amd64.deb
```

The package is built for x86_64 on Ubuntu 24.04, and also installs on Debian 13. It starts at the next login, or when Listastic opens.

To remove it: `sudo apt remove cosmic-ext-alerts`. Evolution's notifier returns at the next login.

## Known limits

- Tried with made-up calendars on a private Evolution Data Server, not yet with every kind of online account.
- English only.

## The crates

| Folder | What it is |
|---|---|
| `eds-calendar` | Calendars and task lists of Evolution Data Server over D-Bus |
| `account-bar` | The warning for an online account that is not working (libcosmic) |
| `anchored` | A card beside the thing it belongs to (libcosmic) |
| `mini-month` | A small month to pick a day from (libcosmic) |
| `cosmic-ext-alerts` | The alert service ([how it works](docs/ALERTS.md)) |

The apps carry a copy of these folders, so none of them is published as a crate.

## Building

Needs Rust (edition 2024), `just`, `pkg-config`, `libglib2.0-dev` and the runtime libraries `libecal-2.0`
and `libedataserver-1.2`.

```sh
just build-release
cargo test --workspace
tools/test-eds.sh test          # needs a private Evolution Data Server (about 8 minutes)
tools/test-eds.sh test-alerts
sudo just install
```

## License

GPL-3.0-or-later. The time zone names in `eds-calendar/src/winzones.rs` come from Unicode CLDR
(Unicode License v3).
