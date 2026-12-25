# GlassLock

A macOS menu bar app that locks your screen behind frosted glass while everything underneath keeps running.

Use it when you step away from a build, a download, a render or a dashboard and don't want anyone touching your Mac. The display stays awake, your apps keep working, and you unlock with Touch ID or your Mac login password.

> [!IMPORTANT]
> GlassLock is not a replacement for the macOS lock screen. See [Security notes](#security-notes) before relying on it.

## Features

- Covers every connected display, and adapts if you plug in or unplug one while locked
- Unlocks with Touch ID or your login password
- Blocks system shortcuts, media keys, Mission Control and trackpad swipes while locked
- Keeps the display from sleeping while locked
- Locks from anywhere with a shortcut you can change
- Shows the date and time on the glass, with animated flames along the bottom edge

## Install

There is no prebuilt download yet, so you build it from source. You need:

- macOS 13 Ventura or later
- Swift 5.10 or later (included with Xcode 15.3+)

From the project folder:

```sh
./build.sh
```

This creates `GlassLock.app` in the same folder. Move it to Applications and open it:

```sh
mv GlassLock.app /Applications/
open /Applications/GlassLock.app
```

GlassLock has no Dock icon. Look for the padlock with a flame in the menu bar.

### Allow Accessibility access

macOS asks for Accessibility access the first time you open the app. GlassLock needs it to block system shortcuts while locked, and it won't lock without it.

1. Open **System Settings → Privacy & Security → Accessibility**.
2. Turn on **GlassLock**.

While access is missing, the GlassLock menu shows **Allow Accessibility Access…**, which takes you to the same place.

## Usage

### Lock

Press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd><kbd>L</kbd>, or choose **Lock Now** from the menu bar icon.

### Unlock

- **Touch ID:** rest your finger on the sensor. GlassLock listens the whole time it's locked, so there's nothing to click first.
- **Password:** type your Mac login password and press <kbd>Return</kbd>.

From the third wrong password in a row, you have to wait before trying again: 2 seconds, then 4, 8, 16, and 30 at most. Touch ID still works during the wait.

## Settings

Everything is in the menu bar icon's menu.

| Menu item | What it does |
| --- | --- |
| **Lock Now** | Locks the screen immediately. Your current shortcut is shown next to it. |
| **Lock Shortcut…** | Opens a window where you can change the shortcut. |
| **Launch at Login** | Starts GlassLock when you log in. A checkmark means it's on. Off by default. |
| **Quit GlassLock** | Quits the app. The shortcut stops working until you open it again. |

### Change the lock shortcut

1. Choose **Lock Shortcut…** from the menu.
2. Click the button showing the current shortcut.
3. Press the new keys. The combination must include <kbd>⌃</kbd> or <kbd>⌘</kbd>.

The change is saved right away. Press <kbd>Esc</kbd> to cancel. If another app already uses the combination, GlassLock tells you and keeps the old one.

### Turn off the animations

GlassLock follows the macOS **Reduce motion** accessibility setting. Turn it on in System Settings to remove the flames, the fade and the wrong-password shake.

## Security notes

GlassLock is meant to stop people nearby from using your Mac while you're briefly away.

- **The screen is blurred, not hidden.** Shapes and movement behind the glass remain visible.
- **It's a regular app, not part of macOS.** If it quits or is force-quit, for example over SSH, the shield disappears.
- **It doesn't lock your macOS session.** For sensitive work or longer absences, use the built-in lock screen (<kbd>⌃</kbd><kbd>⌘</kbd><kbd>Q</kbd>).

Your password is checked locally against your macOS account. GlassLock doesn't store it, and the app makes no network requests of its own.

## Troubleshooting

**It says it needs Accessibility access, but it's already on.**
This can happen after rebuilding, because each build is signed differently. In the Accessibility list, select GlassLock and remove it with **−**, then open the app again and allow access.

**Touch ID isn't offered.**
Check that your Mac has a Touch ID sensor and a fingerprint is enrolled in System Settings. After too many failed scans macOS disables Touch ID until you enter your password, so use your password that time.

**The shortcut does nothing.**
Check that GlassLock is running (its icon is in the menu bar), then try **Lock Now**. If that works, record a different shortcut.

**Launch at Login doesn't work.**
Move the app to Applications, open it from there, and turn the setting on again. Also check that GlassLock is allowed in **System Settings → General → Login Items**.

## Uninstall

1. Turn off **Launch at Login**, then choose **Quit GlassLock**.
2. Delete `GlassLock.app`.
3. Remove GlassLock from the Accessibility list in System Settings.

To delete the saved shortcut too:

```sh
defaults delete com.atasoy.glasslock
```
