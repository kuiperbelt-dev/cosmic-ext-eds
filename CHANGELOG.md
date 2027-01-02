# Changelog

## 0.2.0 (2027-01-01)

- With sync connected in Listastic, the times, repeats and flags it keeps for your Google and Microsoft lists are
  exchanged while its window is closed too: shortly after you log in, after a change, after sleep, and every 10 minutes.

## 0.1.4 (2026-12-30)

- The words of the notifications are ready for translation. English is the only language so far.
- A Google reminder made while offline rings at its time even if Listastic was closed when you came back online.

## 0.1.3 (2026-12-30)

- Security: an event in a shared calendar or an invitation could make the calendar service send a file of your
  computer to the server when you answered its alert (CVE-2026-110777 in Evolution Data Server). Alerts leaves such
  attachments out.

## 0.1.2 (2026-12-29)

- Alerts builds and runs on Fedora 45.

## 0.1.1 (2026-12-28)

- New ID, `dev.kuiperbelt.Alerts`. Your choice of who alerts stays, and apps not updated yet keep working.
- An alert has one snooze button, 10 minutes, instead of three, and no line about clicking it.
- Listastic can show until when a reminder is snoozed.
- A Google task with a date and no time can alert at 9:00 on the day or the day before, as set in Listastic.
- Messages in plain words.
- Snoozing or dismissing a reminder from an app gets an answer within a few seconds, also right after you sign in
  while your calendars are still slow to respond. If it could not be done, nothing changes and you can try again.
- On Fedora, the apps show a dnf command for installing Online Accounts, not an apt one.

## 0.1.0 (2026-12-26)

- Alarms of your calendars and task lists as COSMIC notifications.
- Snooze and dismiss from the notification, shared with Evolution.
- Reminder times you set on Google tasks alert too, though Google does not store them.
- A notification when an online account needs you to sign in again.
