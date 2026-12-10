---
name: device-check
description: Use when a viOS UI change needs checking on a real device (UI workflow step 10) — the owner's phone over wireless adb or the viOS emulator — with screenshots, a 130% font pass, TalkBack and Accessibility Scanner.
---

# Device check (UI workflow step 10)

The main session runs this with the owner, since it needs their phone.

## 1. Connect
```bash
adb devices                       # phone already paired?
adb connect <ip>:<port>           # if not: ask the owner for the port from
                                  # Developer options → Wireless debugging
```
No phone? Start the emulator (Flutter doesn't list it; call it directly; add `-no-snapshot-load` if boot hangs):
```bash
"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd viOS
```

## 2. Run
```bash
flutter run -d <device> --dart-define-from-file=env/dev.json
```
Run it in the background; it updates in place on hot reload.

## 3. Screenshot each changed screen
```bash
adb -s <device> exec-out screencap -p > <scratchpad>/<screen>.png
```
Save to the session scratchpad, never the repo. Read each PNG and compare it with the approved artboard.

## 4. 130% font
```bash
adb -s <device> shell settings put system font_scale 1.3
# screenshot the changed screens again
adb -s <device> shell settings put system font_scale 1.0   # always restore
```
Changing the scale restarts the app. The owner uses 1.0: list 130%-only issues as low priority and don't fix them unasked.

## 5. Accessibility
Ask the owner to do one pass with Accessibility Scanner and one with TalkBack on the changed screens, and tell you what it flagged. You can't drive these yourself.

## 6. Report
What each check found, per screen. Say plainly which checks couldn't run (no device, owner unavailable). If something stutters, suggest DevTools.
