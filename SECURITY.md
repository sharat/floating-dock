# Security

## Reporting a problem

Please don't open a public issue. Use **Report a vulnerability** on this repository's Security tab.
Include the version, what happens and how to reproduce it.

Only the latest release gets fixes.

## What the app can do

Useful to know when judging a report:

- It runs as you, without the App Sandbox, because it opens other apps and changes system settings.
- It uses the network for one thing: when you add a website, it asks that site for its icon, once. It sends
  no cookies or sign-ins, leaves out anything after `?` in the address, and stops at 1 MB per file. Other
  hosts are only contacted if the site links or redirects to them, over https. There is no updater.
- It runs two system tools, `/usr/bin/shortcuts` and `/usr/bin/osascript`, always with fixed
  arguments or a Shortcut's identifier, never through a shell.
- It opens whatever is on the bar. Anything able to edit `~/Library/Application Support/Floating Dock/`
  already runs as you, and can change what the bar opens.
- The shortcut is registered as a single key combination. The app can't see other typing, and doesn't
  ask for Accessibility or Input Monitoring.
- Only `http` and `https` addresses can be added as websites. Hover over one to see where it goes.
- Releases are not notarised by Apple. `SHA256SUMS.txt` only catches a damaged download. To check that
  GitHub Actions built a file from this repository, see [Install](README.md#install).
