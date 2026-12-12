# Clip

Build Clip using the [instructions below](#building), then open **Clip.app** in this folder. Look for the clipboard icon in the menu bar. Clip has no Dock icon and does not start at login. Choose **Quit Clip** to end the session. Opening the app again starts with empty history.

## Using Clip

Copy text, a link or an image, then press **⌥V** where you want to paste. Clip tries to open near the text cursor and falls back to the pointer. Use **Settings…** in the menu bar to change the shortcut, location, appearance and motion speed. Only settings are saved.

| Action | Result |
| --- | --- |
| Type, click the magnifier or press ⌘F | Search copied text and URLs |
| ↑ / ↓ | Move the selection |
| Return or click | Paste, retaining available rich text or HTML |
| Shift-Return or Shift-click | Paste as plain text |
| Hover for a second or press Space with no search | Enlarge an image or expand a four-line text preview to up to ten lines |
| Scroll over expanded text or use Page Up / Page Down | Read beyond ten lines |
| Delete | Remove the selection, or edit the filter when searching |
| Esc | Leave search, or dismiss the popup if search is closed |
| Outside click or ⌥V again | Dismiss |

**Clear all** clears the history in Clip. The Mac's current clipboard is separate and keeps its last item. Choosing an item places it on that clipboard, moves it to the top of Clip and attempts to paste it. Recopying the same text updates the stored formatting.

## Appearance and motion

The popup shows the item count and a single moving selection highlight. The bottom row shows a character count, link domain or original image dimensions, along with the time since you copied the item. You can hide the keyboard hints in Settings.

**Motion** sets the opening time from 0 to 320 ms and scales the other transitions to match. The default is 212 ms. Choose **Instant** or enable macOS Reduce Motion to turn off transitions. The one-second hover delay is independent of this setting. You can select an item as soon as the popup opens. The popup releases keyboard focus before the closing animation finishes.

## macOS permissions

- Choose **Enable Direct Paste…** from the menu bar and allow Clip in **System Settings → Privacy & Security → Accessibility**. This also lets Clip find the text cursor in apps that provide its position. Without that permission, selecting an item copies it and you can paste it with **⌘V**.
- If macOS asks about pasteboard access, allow it for Clip to collect new copies. If the shortcut is already taken, choose another in Settings.
- This is a locally signed build. If you move or rebuild it, macOS may need you to grant Accessibility again.

## Local history

Up to 100 items are held in the app's memory, including any passwords or codes copied as text. Clip does not save a history file or send copies over a network. You can clear the list or quit to discard history. Finder file references, audio and video are excluded. The app checks the pasteboard about every 100 ms, so copies that replace each other faster than this can be missed. Large images can use significant memory. Search checks the full text and paste uses the full original, regardless of preview length.

## Building

The build uses macOS 14 or later, Swift, AppKit and the macOS command line tools. There are no third-party packages. Run these commands from this folder. Quit the running app before rebuilding.

```sh
bash build.sh test
bash build.sh
open Clip.app
```

Tests use a separate pasteboard and synthetic data. They exercise data handling, window layout, keyboard actions, scrolling, ordering, animation interruption and rapid reopening. The test timing measures the call to show the window, excluding screen refresh and external caret lookup. The private pasteboard tests do not send keystrokes into another application.
