# simpleRDP 1.3.6 (build 9)

## Live resolution changes

- Choose **Display** next to **Disconnect** to resize the remote desktop in the
  current tab. On supported servers, simpleRDP now uses RDP Display Control
  instead of reconnecting, so changing resolution no longer triggers a second
  login. Other tabs keep their own connections and display settings.
- The status bar shows the dimensions of the desktop image actually received,
  not the size requested. The selected size also stays in that tab’s connection
  form for the next connection. Saved favorites are unchanged.
- Fixed a disconnect when enlarging the desktop beyond its initial size, such as
  going from 1280×800 to 1920×1080. The planar bitmap decoder now grows with
  the drawing surface so it can decode wider or taller updates.
- simpleRDP checks each server’s advertised pixel limit before sending a resize.
  If the request exceeds that limit, live resize is unavailable, or the new
  image does not arrive within eight seconds, the status bar explains what
  happened. You can still choose a starting resolution and reconnect manually.
- If a connection ends shortly after a resize, the error message includes the
  original and requested sizes, last drawing surface size, server pixel limit,
  and FreeRDP and RDP error codes.

## Quitting with active connections

- Fixed a hang where **⌘Q** disconnected remote desktops but left the app open.
  simpleRDP now finishes quitting after session and download workers stop,
  without requiring a force quit.

## Earlier in 1.3: multiple sessions in one window

- Open independent connection tabs with **+** or **⌘T**.
- Switching tabs keeps other connections running. Closing an active tab asks for
  confirmation and disconnects only that session. Closing the window or quitting
  disconnects all sessions; shutdown waits for session/download workers.
- Keyboard focus and held keys are released when leaving a desktop.

## Destination-first remote file downloads

- Copy files remotely with Ctrl+C, a context menu, or an application menu. A
  non-blocking **Download Remote Files…** toolbar button appears in that tab.
- Choose a destination before file contents are requested. Files download into a
  private hidden `.simpleRDP-download-<UUID>` directory in the selected folder,
  then move into place with collision-safe names. No application clipboard cache
  is created, and downloaded file URLs never replace the Mac clipboard.
- Progress, Cancel, Dismiss, and Show Download in Finder are available. Downloads
  remain with their originating session when switching tabs.
- Clipboard changes/disconnection cancel unfinished transfers. Normal cancellation
  removes partial files; final move failures preserve completed files and report
  their recovery location. Once local finalization begins it finishes even if the
  session closes, preventing a half-cancelled save.
- A forced quit or crash may leave a hidden partial directory in the selected
  destination. It can be removed manually (Finder **⌘⇧.** shows hidden files).
  The app does not scan users’ folders or keep a persistent destination registry.

## Clipboard ownership

- Remote text automatically copies to the Mac clipboard **from the selected tab**,
  with no prompt. Background tabs and late replies cannot overwrite it. Switching
  tabs does not replay a previous remote text copy.
- A single Mac clipboard monitor routes a new local copy to the selected connected
  tab while the app is active. Clipboard changes observed while the app is inactive
  wait until the app is active. Mac files stream from their original locations;
  no duplicate local cache is needed. Paste remotely with Ctrl+V.
- Switching tabs does not send stale Mac contents to another machine. To paste the
  same local items into a second session, copy them again on the Mac first.
- Remote text is not echoed into another session. Local clipboard snapshots stay
  associated with the session that advertised them. New local copies wait while
  that selected session is downloading remote files.
- Local file clipboard still supports regular files, not folders. Remote downloads
  support validated folder hierarchies. Image/rich-text clipboard formats are not
  added in this release. Server clipboard/file-redirection support is required.

## Validation

- All 27 automated regression tests passed. New coverage includes Display Control
  negotiation, server pixel limits, and decoding a full-width bitmap row after
  growing the desktop. Existing tests cover tabs, clipboard routing, file
  transfers, cancellation, and safety checks.
- Two simultaneous local FreeRDP sessions stayed connected while resizing down,
  returning to the original size, and growing beyond it to 1920×1080 and
  2560×1440. A separate AppKit test verified that quitting waits for pending
  work and then exits.
- Live Windows and xrdp interoperability and visual testing remain manual
  release checks.