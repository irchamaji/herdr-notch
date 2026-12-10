# Herdr Notch

> [!IMPORTANT]
> **Archived.** Herdr Notch is being merged into [NotchPing](https://github.com/irchamaji/notchping) as
> a module, and this repository will no longer be updated. Use NotchPing for new installs.

Shows Herdr agent alerts as a panel that grows out of the Mac notch. Click it to jump to the agent,
flick it upwards to put it away, right-click it to mute or open Settings.

Needs macOS 14 or later, Swift (Xcode command line tools), and Herdr in `~/Applications/Herdr.app`
with `herdr-app` in `~/.local/bin`.

## Install

```sh
./install.sh
```

This builds `~/Applications/HerdrNotch.app` and copies the mod to
`~/.config/herdr-app/mods/notch-alerts`. Then add a `notch-alerts` block to your Herdr layout; the
mod draws nothing, so a floating block works.

## Settings

Open them in any of these ways:

- Search "HerdrNotch" in Spotlight, or open it from `~/Applications`.
- Right-click an alert and choose Settings.
- Run `open ~/Applications/HerdrNotch.app`.

For each of "Needs you" and "Finished" you can choose whether it shows, how long it stays and which
sound it plays. Volume and mute apply to both.

## How alerts queue

- "Needs you" goes before "Finished", and interrupts a "Finished" that is on show.
- Within each kind, first come, first shown. A terminal has one alert at a time.
- While the pointer is on the panel, the alert under it is not swapped.
- An alert is taken back once its agent is answered, looked at, or closed.

## Develop

```sh
./build.sh   # the app only
./demo.sh    # two sample alerts
./test.sh    # queue and mod tests (needs Node 22.12 or later)
```

If alerts stop showing, save the log first, then restart the app (the next alert starts it):

```sh
log show --last 1d --predicate 'subsystem == "dev.ircham.herdr-notch"' > herdr-notch.log
pkill -x HerdrNotch
```

## Credits

The files in `mod/` are adapted from the `better-alerts` mod in
[munza/herdr-mods](https://github.com/munza/herdr-mods), under the Apache License 2.0. See
`mod/LICENSE` and `mod/NOTICE`.

## License

MIT, see `LICENSE`. The exception is `mod/`, which is under the Apache License 2.0 as above.
