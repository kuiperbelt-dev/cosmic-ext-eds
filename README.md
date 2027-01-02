# cosmic-ext-eds

Calendar and task alarms as COSMIC notifications, and the Evolution Data Server code behind them.

[What's new](https://github.com/kuiperbelt-dev/cosmic-ext-eds/blob/main/CHANGELOG.md)

Evolution Data Server (EDS) is the part of a Linux desktop that keeps calendars and syncs them with your accounts. If you have [Calendar](https://github.com/kuiperbelt-dev/cosmic-ext-calendar) or [Listastic](https://github.com/kuiperbelt-dev/cosmic-ext-listastic), you already have the alert service: their releases come with the same package.

## The alert service

`cosmic-ext-alerts` shows the alerts of your calendars and task lists as COSMIC notifications, also when the apps are closed. You can snooze or dismiss them right there, and Evolution knows about it. A click opens the event in Calendar or the task in Listastic.

If you connected sync in Listastic (Google Drive, Nextcloud or another WebDAV server), the service also has Listastic exchange what it keeps for your Google and Microsoft lists while its window is closed.

On COSMIC it takes the place of Evolution's own reminders, so you don't get everything twice. On other desktops it does nothing.

## Install

For Pop!_OS, Ubuntu 24.04 or newer, Debian 13, and Fedora 44 and 45, on 64-bit Intel and AMD processors.

On Pop!_OS, Ubuntu and Debian, add my package source once, and you get updates with the rest of your system:

```sh
wget https://apt.kuiperbelt.dev/kuiperbelt-archive.deb
sudo apt install ./kuiperbelt-archive.deb
sudo apt update
sudo apt install cosmic-ext-alerts
```

After that all my apps are in COSMIC Store too.

On Fedora:

```sh
sudo curl -Lo /etc/yum.repos.d/kuiperbelt.repo \
  https://dnf.kuiperbelt.dev/kuiperbelt.repo
sudo dnf install cosmic-ext-alerts
```

To install without the package source, download the `.deb` from the [releases page](https://github.com/kuiperbelt-dev/cosmic-ext-eds/releases), open a terminal in that folder and run `sudo apt install ./cosmic-ext-alerts_*_amd64.deb`. The Fedora `.rpm` is on the same page.

It starts when you log in, or when one of the apps opens. After `sudo apt remove cosmic-ext-alerts`, Evolution's reminders are back at the next login.

## Known limits

- It was tried with made-up calendars on a test server, not with every kind of online account.
- English only.

## Privacy and files

It doesn't collect anything and makes no network connections of its own. The exchange is done by Listastic, which the service starts only when you connected sync there. What it has shown and snoozed is in `~/.local/state/cosmic-ext-alerts/`.

## The shared code

Calendar and Listastic share this code for reading and changing calendars and task lists.

| Folder | What it is |
|---|---|
| `cosmic-ext-alerts` | The alert service ([how it works](https://github.com/kuiperbelt-dev/cosmic-ext-eds/blob/main/docs/ALERTS.md)) |
| `eds-calendar` | Calendars and task lists of Evolution Data Server, over D-Bus |
| `account-bar` | The warning when an online account isn't working |
| `anchored` | A card beside the thing it belongs to |
| `mini-month` | A small month to pick a day from |

The last three are widgets for libcosmic. The apps carry a copy of these folders, so none of them is on crates.io.

## Build it yourself

You need a current stable [Rust](https://rustup.rs) and these packages:

```sh
sudo apt install build-essential just pkg-config libglib2.0-dev libecal-2.0-3 libedataserver-1.2-27t64
git clone https://github.com/kuiperbelt-dev/cosmic-ext-eds
cd cosmic-ext-eds
just build-release
sudo just install
```

## Feedback and contributing

My apps don't phone home, so I only know what you tell me. What broke, what's missing, what gets on your nerves? [Send feedback](https://kuiperbelt.dev/feedback/) or open an [issue](https://github.com/kuiperbelt-dev/cosmic-ext-eds/issues). Tell me if you like something, too.

If you like to tinker, it's all here. Take it apart, build your own version, send me a pull request.

## License

[GPL-3.0-or-later](https://github.com/kuiperbelt-dev/cosmic-ext-eds/blob/main/LICENSE). [THIRD-PARTY-LICENSES.md](https://github.com/kuiperbelt-dev/cosmic-ext-eds/blob/main/THIRD-PARTY-LICENSES.md) lists everything built into the alert service. The time zone names in `eds-calendar/src/winzones.rs` come from Unicode CLDR (Unicode License v3).

COSMIC is a trademark of System76, Inc. This is an independent project and is not affiliated with or endorsed by System76.

This project was written with substantial help from AI coding tools, and reviewed and tested by a human.
