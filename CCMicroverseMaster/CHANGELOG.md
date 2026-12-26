# Changelog — Microverse Master

Newest first. In-game, view this with `edit /CHANGELOG.md`.

---

## v1.3.1

- Fixed the menu highlight: the menu was drawn before `selected` was declared
  as a local, so it was drawn with a nil selection.

## v1.3

- Monitor lines are now placed with setCursorPos (monitors do not interpret
  `write("
")`, which collapsed everything onto one line).
- Fixed `os.pullEventTimeout` usage in the rednet polling loops (that function
  does not exist in CC:Tweaked; polling now uses a proper helper).
- Header shortened to `MM MASTER v<version>`.

## v1.0

First release.

- Wireless rednet polling of Managers; touch start on an Advanced monitor
  (first idle slave, one dispatch per second).
- Token queue: items renamed to a mission's display name in an adjacent
  inventory dispatch one mission per count; tokens are reinserted into the
  AE network via the ME Bridge only after a successful mission.
- Slave progress bars, `[Working /]` spinner and red errors on the monitor.
