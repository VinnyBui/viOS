---
name: tweak
description: Use for a small viOS UI change on an existing screen — spacing, colour, copy, one widget. Runs flutter-engineer, then a device check, then the App Map update.
argument-hint: "<what to change, on which screen>"
---

# Small tweak

For changes too small for `/feature`: no spec, no mocks. If it adds a screen or changes what data a screen shows, use `/feature` instead.

1. **Engineer.** Send `flutter-engineer` in Tweak mode: the change in the owner's words, the screen and its file if known. It polishes (`emil-design-eng`). There's no QA step here, so tell it to run the full analyze and test suite.
2. **Device check.** Run `/device-check` on the changed screen with the owner.
3. **App Map.** If the change is visible, send `map-keeper` with the screens it touches.
4. **Security review.** Run `/security-review` if code logic changed (skip for pure style/copy).
5. **Report** what each step found, then ask before committing.
