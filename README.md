# cosmic-ext-eds

The code [Calendar](https://github.com/kuiperbelt-dev/cosmic-ext-calendar) and [Listastic](https://github.com/kuiperbelt-dev/cosmic-ext-listastic) share for reading and changing calendars and task lists, and the service that shows their alerts. EDS is Evolution Data Server, the part of a Linux desktop that keeps calendars and syncs them with your accounts.

| Folder | What it is |
|---|---|
| `cosmic-ext-alerts` | The alert service ([how it works](docs/ALERTS.md)) |
| `eds-calendar` | Calendars and task lists of Evolution Data Server, over D-Bus |
| `account-bar` | The warning when an online account isn't working |
| `anchored` | A card beside the thing it belongs to |
| `mini-month` | A small month to pick a day from |

The last three are widgets for libcosmic. The apps carry a copy of these folders, so none of them is on crates.io.

[What's new](CHANGELOG.md)

## The alert service

`cosmic-ext-alerts` shows the alerts of your calendars and task lists as COSMIC notifications, also when the apps are closed. You can snooze or dismiss them right there, and Evolution knows about it. A click opens the event in Calendar or the task in Listastic.

On COSMIC it takes the place of Evolution's own reminders, so you don't get everything twice. On other desktops it does nothing.

## Install

Add my package source once, and you get updates with the rest of your system:

```sh
curl -LO https://apt.kuiperbelt.dev/kuiperbelt-archive.deb
sudo apt install ./kuiperbelt-archive.deb
sudo apt update
sudo apt install cosmic-ext-alerts
```

After that all my apps are in COSMIC Store too.

If you'd rather not add it, download the `.deb` from the [releases page](https://github.com/kuiperbelt-dev/cosmic-ext-eds/releases), open a terminal in the folder it's in, and run:

```sh
sudo apt install ./cosmic-ext-alerts_*_amd64.deb
```

On Fedora:

```sh
sudo curl -Lo /etc/yum.repos.d/kuiperbelt.repo \
  https://dnf.kuiperbelt.dev/kuiperbelt.repo
sudo dnf install cosmic-ext-alerts
```

It's for Pop!_OS, Ubuntu 24.04 or newer, Debian 13, and Fedora 44 and 45, on 64-bit Intel and AMD processors.

You don't need this if you have Calendar or Listastic: their releases come with the same package. It starts when you log in, or when one of the apps opens. After `sudo apt remove cosmic-ext-alerts`, Evolution's reminders are back at the next login.

## Known limits

- It was tried with made-up calendars on a test server, not with every kind of online account.
- English only.

## Privacy and files

It doesn't collect anything and makes no network connections of its own. What it has shown and snoozed is in `~/.local/state/cosmic-ext-alerts/`.

## Build it yourself

You need a current stable [Rust](https://rustup.rs) and these packages:

```sh
sudo apt install build-essential just pkg-config libglib2.0-dev libecal-2.0-3 libedataserver-1.2-27t64
git clone https://github.com/kuiperbelt-dev/cosmic-ext-eds
cd cosmic-ext-eds
just build-release
sudo just install
```

`tools/build-deb.sh` makes the `.deb`. Run it on Ubuntu 24.04 with Rust installed; it gets the rest with `apt`.

`cargo test --workspace` runs the quick tests. `tools/test-eds.sh test` and `tools/test-eds.sh test-alerts` start an Evolution Data Server of their own, and take several minutes.

## Feedback and contributing

My apps don't phone home, so I only know what you tell me. What broke, what's missing, what gets on your nerves? [Send feedback](https://kuiperbelt.dev/feedback/) or open an [issue](https://github.com/kuiperbelt-dev/cosmic-ext-eds/issues). Tell me if you like something, too.

If you like to tinker, it's all here. Take it apart, build your own version, send me a pull request.

## License

[GPL-3.0-or-later](LICENSE). [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md) lists everything built into the alert service. The time zone names in `eds-calendar/src/winzones.rs` come from Unicode CLDR (Unicode License v3).

COSMIC is a trademark of System76, Inc. This is an independent project and is not affiliated with or endorsed by System76.

This project was written with substantial help from AI coding tools, and reviewed and tested by a human.
