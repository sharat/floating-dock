# How it works

Floating Dock is a Swift package with two parts and no dependencies.

| Part | Holds | Tested by |
| --- | --- | --- |
| `Sources/DockCore` | Saved setup, snapping, search and ranking. No windows. | `swift test` |
| `Sources/FloatingDock` | Windows, the shortcut, system switches, opening things. | Hand |

`AppModel` holds the setup. Changing `config` saves it and tells `AppDelegate`, which updates the bar
and shortcut.

## The bar

`BarController` owns a `BarPanel`: a non-activating `NSPanel`, so clicks never take focus. It works out
the frame with `SnapGeometry` inside the screen's `visibleFrame`, which already leaves out the Dock and
menu bar. The position is stored as an edge and a fraction along it, so it survives resolution changes.
Icons shrink if there are too many to fit.

At rest the window shrinks to a clear strip, 2 points thick, along the edge of the screen. Clicks pass through
it, but it still hears the pointer arrive. If the pointer is still there after a moment, the window takes its full size and
the glass slides in. While it is in sight a timer checks the pointer, because enter and leave events go missing when a
window changes size under it. The strip is 8 points where the pointer doesn't stop at the edge, as beside another
monitor, the Dock or the menu bar. The bar never hides while VoiceOver is on.

With hiding turned off, only the icons fade at rest. The glass stays at full strength and uses `NSGlassEffectView`'s regular
style, because that is the one macOS restyles to match the person's settings.

`RunningApps` watches the workspace's list of running apps for the dots beside open ones. Its launch
notifications would miss menu bar apps.

## The popup

`HotKeyCenter` registers one combination with Carbon, still the only way that needs no permission.
`PaletteController` shows a `PalettePanel`, which can take the keyboard without making the app active,
and makes a new `PaletteModel` each time so it always starts clean.

- **Before typing:** `Ranker.recent` lists the latest items, then fills up from the bar.
- **While typing:** `Ranker.rank` scores each title by kind of match, from exact down to scattered
  letters. Use adds a boost that fades over weeks and is too small to beat a better kind of match.

`AppCatalog` gathers apps from the Applications folders, pages from `SettingsCatalog` and Shortcuts from
`/usr/bin/shortcuts`. A test checks that every settings page still exists on the Mac running it.

## Switches

`SystemSwitch` reads and sets each one, always off the main thread: the first Bluetooth read alone can
take over two seconds. After a change it waits for macOS to report the new state, and shows that.

| Switch | Uses |
| --- | --- |
| Wi-Fi | CoreWLAN |
| Mute | CoreAudio, on the current output |
| Dark mode, hiding the Dock | System Events through `osascript`; macOS asks permission |
| Bluetooth | Undocumented IOBluetooth calls, looked up at run time |

macOS asks permission for Bluetooth even to read it, so its state isn't read until the switch is first used.
If its calls disappear, the popup sends people to Bluetooth settings.

## Saved files

`~/Library/Application Support/Floating Dock/` holds `config.json`, `usage.json` and `Icons/`, one PNG for each
website, which `SiteIcon` fetches when the website is added. `IconDecoder` runs a second copy of the app, locked
down, to decode it. A `config.json` that
can't be read is moved aside as `config-backup-….json`, never overwritten.
