# Offboarding checklist (archive herdr-notch)

Do these in order. Nothing here has been run yet.

## Before archiving: wait for the merge
- [ ] NotchPing has the expanding alert panel and the Herdr mod (see `HANDOVER.md`).
- [ ] The "alerts stop showing" bug (`f0a71f4`) is understood or at least not carried over.
- [ ] Commit the README notice, `HANDOVER.md` and this file, then push to `main`.
- [ ] Optional: tag the last standalone state, e.g. `git tag v0.1.0-final && git push --tags`.

## Archive the repo
- [ ] `gh repo archive irchamaji/herdr-notch` (read-only; reversible with `gh repo unarchive`).
- [ ] Set the repo description to "Archived: moved into NotchPing".

## Clean this Mac (after NotchPing replaces it)
- [ ] Quit and remove the app: `pkill -x HerdrNotch; rm -rf ~/Applications/HerdrNotch.app`
- [ ] Remove the mod: `rm -rf ~/.config/herdr-app/mods/notch-alerts`
- [ ] Remove the `notch-alerts` block from the Herdr layout.
- [ ] Remove preferences: `defaults delete dev.ircham.herdr-notch` (check the bundle id in `Info.plist` first).
- [ ] Remove the leftover socket: `rm -f "$TMPDIR/herdr-notch.sock"`
- [ ] Keep the local clone until the merge is verified, then delete or move it to an archive folder.

## Keep when moving code
- `mod/LICENSE` and `mod/NOTICE` (Apache-2.0, from munza/herdr-mods `better-alerts`).
- `LICENSE` (MIT) for the Swift code, and credit in NotchPing's README.
