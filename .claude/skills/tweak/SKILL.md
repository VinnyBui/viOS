---
name: tweak
description: Use for a small viOS UI change on an existing screen — spacing, colour, copy, one widget. Makes the change, then a device check, then the App Map update.
argument-hint: "<what to change, on which screen>"
---

# Small tweak

For changes too small for `/feature`: no spec, no mocks. If it adds a screen or changes what data a screen shows, use `/feature` instead.

1. **Change.** Read `design-principles` first; if the change clashes with one, tell the owner before making it. Make it in the main session when it takes about a dozen tool calls or fewer. For anything bigger, send `flutter-engineer` in Tweak mode with the change in the owner's words, the screen and its file if known. Either way, polish with `emil-design-eng` and run the full analyze and test suite, since there's no QA step here.
2. **Device check.** Run `/device-check` on the changed screen with the owner.
3. **App Map.** If the change is visible, send `map-keeper` with the screens it touches.
4. **Security review.** Run `/security-review` if code logic changed (skip for pure style/copy).
5. **Report** what each step found, then ask. The owner's yes covers shipping it with `/ship`.
