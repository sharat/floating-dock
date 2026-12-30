# Security

## Reporting a problem

Please don't open a public issue. Use **Report a vulnerability** on this repository's Security tab.
Include the version, what happens and how to reproduce it.

Only the latest release gets fixes.

## What the app can do

Useful to know when judging a report:

- It runs as you, without the App Sandbox, because it opens other apps and changes system settings.
- It uses the network for one thing, a website's icon, once, when you add the website. There is no updater.
  See [Website icons](#website-icons).
- It runs two system tools, `/usr/bin/shortcuts` and `/usr/bin/osascript`, always with fixed
  arguments or a Shortcut's identifier, never through a shell.
- It opens whatever is on the bar. Anything able to edit `~/Library/Application Support/Floating Dock/`
  already runs as you, and can change what the bar opens.
- The shortcut is registered as a single key combination. The app can't see other typing, and doesn't
  ask for Accessibility or Input Monitoring.
- Only `http` and `https` addresses can be added as websites. Hover over one to see where it goes.
- Releases are not notarised by Apple. `SHA256SUMS.txt` only catches a damaged download. To check that
  GitHub Actions built a file from this repository, see [Install](README.md#install).

## Website icons

Everything a site sends is treated as hostile.

- **What is sent:** a plain request for the site's front page, then for its icon. Never the full address
  you added, cookies, sign-ins, certificates or a referrer. The site does see your IP address, as it would
  in a browser.
- **Who is asked:** the site itself. Icons and redirects can lead to another server only over https, on
  the standard port, and only if its address is on the public internet, so a page can't aim the app at
  your own network.
- **How much:** 1 MB a file, six icons, 30 seconds in all.
- **Decoding:** only PNG, JPEG and ICO, in a separate process that can't open files, use the network, or
  start or signal other programs. It is killed after 5 seconds. All the app accepts back is a square of
  pixels of exactly the right size, from which it writes its own PNG.

Two things this can't prevent: a site choosing an icon that looks like another app's, so hover over it to
see the address, and a flaw in macOS's own networking or sandbox.
