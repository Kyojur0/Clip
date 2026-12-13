# Clip

Build Clip using the [instructions below](#building), then open **Clip.app** in this folder. Look for the clipboard icon in the menu bar. Clip has no Dock icon and does not start at login. Choose **Quit Clip** to end the session. Opening the app again starts with empty history.

## Using Clip

Copy text, a link or an image, then press **⌥V** where you want to paste. Clip tries to open near the text cursor and falls back to the pointer. Use **Settings…** in the menu bar to change the shortcut, location, row size, appearance and motion speed. Only settings are saved. The shortcuts and behaviours below use the defaults.

| Action | Result |
| --- | --- |
| All, Text, Links or Images | Filter the list immediately |
| Type, click the magnifier or press ⌘F | Search the full text |
| ⌘1 through ⌘9 | Paste the corresponding result while Clip is open |
| ↑ / ↓ | Move the selection |
| Return or click | Paste, retaining available rich text or HTML |
| Shift-Return or Shift-click | Paste as plain text |
| Hover for 250 ms or press Space with no search | Enlarge an image or expand a text preview to up to ten lines |
| Scroll over expanded text or use Page Up / Page Down | Read beyond ten lines |
| Delete | Remove the selection, or edit the filter when searching |
| Esc | Reset active filters or search, then dismiss the popup |
| Outside click or ⌥V again | Dismiss |

**Clear all** clears the history in Clip. The Mac's current clipboard is separate and keeps its last item. Choosing an item places it on that clipboard, moves it to the top of Clip and attempts to paste it. Recopying the same text updates the stored formatting.

## Finding a clip

Open Clip with **⌥V**. The filter bar and numbered shortcuts appear immediately. Select **Links** to see just your copied links, then press **⌘2** to paste the second one. **Text** excludes links. Selecting **Images** clears the text query and shows copied images. Use **Reset** or press **Esc** to return to all items. The next time you open Clip, it starts with all filters cleared.

The first nine results are numbered in their filtered order. Type ordinary digits to search for phone numbers, addresses or codes. Number shortcuts work only inside Clip.

## Settings and live preview

Choose **Settings…** from the menu bar. Changes take effect as you make them. The preview uses four built-in samples and the same clipboard view as the real popup. Select **History** or **Empty**, try the filters, or click **Replay**. Preview selections and both sample clearing controls leave your real history and system clipboard alone.

- **General** controls the shortcut, placement, direct paste, preferred formatting and numbered shortcuts. With direct paste off, choosing a clip places it on the system clipboard for manual pasting. With plain text preferred, hold Shift to restore original formatting. Numbered shortcuts can always be visible, appear only while you hold Command, or be disabled.
- **Appearance** includes dark, light and system themes, eight accent colours, row size, 13–20 pt text, 65–100% opacity and keyboard hints.
- **Motion** controls animation, opening speed, spring strength and hover expansion. Click **Test hover timing** to try the delay on the sample image.
- **Advanced** controls which new copies to capture and sets the limit to 25, 50, 100, 200 or 500 clips. Disabling a type does not remove earlier copies. Reducing the limit below the current count asks for confirmation before discarding the oldest clips.

**Reset** restores default preferences. Use **Undo reset** before making another change to restore the previous preferences. This does not recover discarded clips. Your existing shortcut, appearance, row size, keyboard hints, placement and motion settings carry over from 1.2.

## Appearance and motion

**Compact** is the default. It shows single-line excerpts and image thumbnails. Choose **Settings → Appearance → Row size → Comfortable** for four-line previews and larger thumbnails. Both modes support the same hover expansion, scrolling and full-content paste. The popup stays at **472 × 530 points** across filters, searches and hover previews. Only the list scrolls. On smaller screens the window fits within the available desktop.

Empty history, empty categories and searches with no results each have their own illustration and message. **Clear all** leaves the popup open so you can see that the history is empty.

The popup shows the item count and a single moving selection highlight. The bottom row shows a character count, link domain or original image dimensions, along with the time since you copied the item. You can hide the keyboard hints in Settings.

The default opening time is 212 ms. The **Opening** slider scales the other transitions to match. Turn off **Animate Clip** or enable macOS Reduce Motion for instant transitions. Hover expansion has a separate 100–1000 ms delay, initially 250 ms. Space still works when hover expansion is off. You can select an item as soon as the popup opens. The popup releases keyboard focus before the closing animation finishes.

## macOS permissions

- Choose **Enable Direct Paste…** from the menu bar and allow Clip in **System Settings → Privacy & Security → Accessibility**. This also lets Clip find the text cursor in apps that provide its position. Without that permission, selecting an item copies it and you can paste it with **⌘V**.
- If macOS asks about pasteboard access, allow it for Clip to collect new copies. If the shortcut is already taken, choose another in Settings.
- This is a locally signed build. If you move or rebuild it, macOS may need you to grant Accessibility again.

## Local history

Clip keeps the most recent 100 items in memory by default, including any passwords or codes copied as text. Clip does not save a history file or send copies over a network. You can clear the list or quit to discard history. Finder file references, audio and video are excluded. The app checks the pasteboard about every 100 ms, so copies that replace each other faster than this can be missed. Large images can use significant memory. Search checks the full text and paste uses the full original, regardless of preview length.

## Building

The build uses macOS 14 or later, Swift, AppKit and the macOS command line tools. There are no third-party packages. Run these commands from this folder. Quit the running app before rebuilding.

```sh
bash build.sh test
bash build.sh
open Clip.app
```

Tests use a separate pasteboard and synthetic data. They exercise data handling, window layout, keyboard actions, scrolling, ordering, animation interruption, rapid reopening, migration, capture preferences, preview isolation and settings controls. The test timing measures the call to show the window, excluding screen refresh and external caret lookup. The private pasteboard tests do not send keystrokes into another application.
