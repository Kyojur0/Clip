# Clip

**v1.6.0** · [Website and interactive demo](https://clip-for-mac.vercel.app/)

Build Clip using the [instructions below](#building), then open **Clip.app** in this folder. Look for the clipboard icon in the menu bar. Clip has no Dock icon and does not start at login. Choose **Quit Clip** to end the session. Opening the app again starts with empty history.

## Using Clip

Copy text, a link or an image, then press **⌥V** where you want to paste. Clip tries to open near the text cursor and falls back to the pointer. Use **Settings…** in the menu bar to change the shortcut, location, row size, appearance and motion speed. Settings are saved locally. An optional KLIPY key is stored in your login Keychain. The shortcuts and behaviours below use the defaults.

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

## Clipboard and GIFs in 1.6

The **All** list uses rounded rows with character counts, link domains or image dimensions in the footer. **Images** opens a two-column gallery. Use the arrow keys to move between thumbnails. Hovering zooms the preview, and choosing a thumbnail pastes the original image.

**Discover** opens with animated category covers. Select a category or start typing. Suggestions appear above the results as you type. Star a GIF to add it to **Favourites**. **Recent** lists up to 30 picks. Both lists keep references in memory for this session and clear on quit.

Press **⌥V** and then **Shift-Tab** to jump straight to GIFs. Clip starts with 15 original animated samples generated locally at build time. Try **cat crying**, browse categories, or scroll vertically. Use the arrows and Return, or click a GIF to paste it. With direct paste off, use ⌘V after choosing. Some apps only accept a still image or a link. When opened over Codex desktop, the GIF picker pastes the original online GIF link as text. Inline playback depends on the chat client. For offline GIFs in Codex and single GIFs in Discord desktop, Clip hands off a temporary .gif file attachment to preserve animation. The file is removed after 10 minutes or on normal quit. Send the attachment before it expires, or pick the GIF again. Shift-Return still pastes the online link.

For live search, choose **Set up online GIFs…** in the picker or **Settings → Advanced → Online GIFs**. Create a platform under **API Keys** in the [KLIPY Partner Panel](https://partner.klipy.com/) and enter the app key in Clip. [KLIPY’s quickstart](https://docs.klipy.com/) describes testing limits and production approval. A copied key can appear in clipboard managers like any other text. Keep it out of source control and clear sensitive copies after setup.

The category covers and search suggestions are local. With online GIFs enabled, choosing a category or typing in GIFs requests results from KLIPY. Search can send partial queries while you type, at most once every 320 ms during continuous typing. KLIPY receives requests for previews, selected GIFs and share events. **Shift-Return** or **Shift-click** copies or pastes the original online GIF URL. Clip does not upload clipboard history. GIF picks bypass Clip history, but the system clipboard holds your selection. The Settings preview always uses samples. Choose **Disable and remove key** to return to offline samples.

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
- The build uses a local code-signing identity named **Clip Local Code Signing** when available. You can also set **CLIP_SIGN_IDENTITY** to a signing certificate fingerprint. Reuse the same identity for upgrades. The first change of identity can require fresh Accessibility and Keychain approval. Without a certificate, new installations use ad hoc signing and may require approval after each rebuild.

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

## Website

The one-page site lives in [website](website/). It serves static files with no build step or external runtime dependencies. The demo loads the shared catalogue through the website/Resources symlink. When deploying static files, include the contents of Resources under that path. From the repository root, run the following command and open [the local preview](http://127.0.0.1:4173/).

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory website
```

Choose **Try Clip** to use the sample clipboard. The demo uses only built-in examples and a temporary note in the browser. The installed Mac app may intercept ⌥V before the browser receives it. **Get Clip for Mac** links directly to the build instructions on GitHub.

## Clip 1.4

Use Tab and Shift-Tab to switch between Clipboard, Emoji, Symbols, Kaomoji and GIFs. The popup opens on Clipboard. Search by typing or choose a category. Use the arrow keys to navigate and Return to pick. The hand menu changes skin tone for supported emoji. Recent characters and the tone choice last only for this session.

- **Transform** — click **Aa** next to a text clip or link. Choose uppercase, lowercase, title case or plain text, then confirm. The original clip stays intact.
- **Select** — click clips in the order you want to paste them. Click again to deselect. Numbers show the order. You can also start with Command-click or toggle a row with Space outside search. Choose new lines, spaces or commas, then click Paste or press Return. Escape cancels selection.
- Mixed selections use a single rich document. Apps supporting RTFD can receive inline images. Plain-text destinations only receive the text portions. Paste single images individually in apps without rich attachment support.

The offline character catalogue includes fully qualified emoji and names from [Unicode Emoji 15.1](https://www.unicode.org/Public/emoji/15.1/emoji-test.txt), grouped with their available skin tones, under the [Unicode licence](Resources/Unicode-License.txt). Glyph availability depends on macOS.

### Continuous scrolling in 1.4.1

Scroll up and down through all categories in Emoji, Symbols or Kaomoji. Use the category menu to jump to a section, or type to search the whole tab. Page Up and Page Down move the selection vertically. Search and paste controls stay in place.

The bundled catalogue works offline. It includes symbols selected from [UnicodeData 15.1](https://www.unicode.org/Public/15.1.0/ucd/UnicodeData.txt) and single-line faces adapted from [Kaomojikan's dataset](https://github.com/kaomojikan/kaomoji-data/tree/60c92ea4e85279ad42ff525e9a40464ebeb1003e) with English category names and search aliases. See the [Unicode](Resources/Unicode-License.txt) and [Kaomojikan](Resources/Kaomojikan-License.txt) notices. Counts reflect distinct characters, excluding duplicates across groups.
