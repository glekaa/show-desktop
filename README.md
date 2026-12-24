# show-desktop

Win+D for macOS. One hot key hides every visible app at once, the next press brings the same windows back in the same order, with the same app active.

- **Real hiding**, like ⌘H for every app. Nothing is minimized and no windows slide around.
- **Fast.** The desktop is empty about 60–70 ms after the key press, and the windows are back within about 150 ms (measured on an M3 Pro with 3 to 7 windows open).
- **Idle when idle.** Driven by events only, with no polling: 0% CPU at rest.
- **Out of the way.** No Dock icon, no permission prompts, no administrator rights. Starts at login.

## Install

You need the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/glekaa/show-desktop.git
cd show-desktop
./install.sh
```

This builds the program and installs it for the current user only:

| What | Where |
|---|---|
| Program | `~/Library/Application Support/show-desktop/show-desktop` |
| Login agent | `~/Library/LaunchAgents/local.show-desktop.plist` |
| Saved hot key | defaults domain `local.show-desktop` |

`./uninstall.sh` removes all three. Apps hidden by the last press come back first.

## Hot key

The default is ⌥⌘D.

```bash
./hotkey.sh               # show the current hot key
./hotkey.sh ctrl+opt+d    # change it
```

Modifiers are `cmd`, `opt`, `ctrl`, `shift` and `fn`. Keys are letters, digits, punctuation, `f1` to `f19`, arrows, `space`, `tab`, `esc`, `return` and `delete`. If another program already holds the combination, the old one stays.

A hot key is a position on the keyboard, not a character, so it works in every keyboard layout.

> [!NOTE]
> macOS uses ⌥⌘D to turn Dock hiding on and off. If that shortcut is enabled on your Mac, turn it off in System Settings → Keyboard → Keyboard Shortcuts, or choose another hot key. `./hotkey.sh` warns about such conflicts.

## Behavior

- **Windows on screen:** a press shows the desktop. **Empty desktop:** a press undoes the last hide.
- **Only the last hide is undone**, following the Windows model. Hide ten apps, open one, hide it, press again: only that one returns. The other ten stay hidden and can be opened from the Dock or with ⌘Tab.
- **What you hid or minimized yourself is left alone.** If you bring an app back and hide it again, it stays hidden.
- **Full screen:** macOS switches to the desktop with its usual animation (about 0.4 s), and the next press returns to the full-screen app.
- **Spaces:** outside full screen, only apps with windows in the current Space are hidden. Hiding works on whole apps, so their windows in other Spaces hide too.

## How it works

The hot key uses `RegisterEventHotKey`, and apps are hidden and shown through `NSRunningApplication`. A few private SkyLight functions detect full-screen Spaces and hand over the menu bar. If a macOS update removes one of them, the program says so and exits. LaunchServices calls keep the Dock icon away and are optional.

Most of the code deals with these macOS quirks:

- **WindowServer never hides the last ordinary app.** Something has to own the menu bar, so it first goes to an app without windows, preferably Finder. If there is none, show-desktop takes that role itself until the windows return.
- **An ordinary app gets a Dock icon.** The Dock skips apps whose file it cannot find, so show-desktop points the path that the Dock checks first at nothing. If a macOS update changes this, an icon appears while the desktop is shown, and everything else keeps working.
- **Windows of an inactive app come back right under the topmost window.** To restore the order, the topmost app returns first and the others follow from back to front. Apps that do not overlap return together.
- **macOS leaves a full-screen Space only when a window on the desktop becomes key.** An invisible one-point window exists for this.
- **Finder opens a new window if it has none and is active for less than about 0.1 s.** A very quick second press therefore waits until 150 ms have passed since the hide.

## Limitations

- If Finder had windows open, activating it (for example by clicking the desktop) brings them back.
- If windows of two apps were interleaved, they may come back grouped by app.
- System dialogs, such as crash reports, cannot be hidden.
- Three presses about 0.1 s apart in full screen can bring the windows back without returning to the full-screen Space.

## Compatibility

Developed and tested on one Mac: macOS 27.3 beta, Apple silicon, a single display, SIP disabled. The program does not modify the system or other apps, so it should not need SIP disabled, but this has not been tested with SIP on. Multiple displays, multiple desktops and Stage Manager have not been tested either.

## Debugging

Stop the agent, then run the program with a log of its decisions and timings:

```bash
launchctl bootout gui/$(id -u)/local.show-desktop
~/Library/Application\ Support/show-desktop/show-desktop --log
```

`SIGUSR1` acts as a press of the hot key. Run `./install.sh` to start the agent again.
