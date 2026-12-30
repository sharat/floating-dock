# Contributing

Thanks for helping. Bug reports, fixes and ideas are all welcome.

## Before you start

For anything bigger than a small fix, open an issue first so we can agree on the approach. The app
aims to stay quiet and small. Web search, file search, plug-ins and Intel support are out of scope.

## Making a change

1. Fork the repository and create a branch.
2. Read [how it works](docs/architecture.md) to find the right place.
3. Put logic that doesn't need a window in `DockCore`, with a test.
4. Run `swift test`, then `./scripts/build-app.sh` and try the change in the app.
5. Open a pull request saying what changed and how you checked it. Add a screenshot for visual changes.

Please don't add dependencies.

## Try these by hand

The windows can't be covered by unit tests, so check the ones near your change:

- The bar snaps to all four edges and stays clear of the Dock and menu bar.
- Opening the popup leaves the current app in front, and Esc returns to it.
- The first popup after launch opens at once.
- Reduce Transparency, Increase Contrast, Reduce Motion, light and dark all look right.

## Releasing

For maintainers:

1. Update `CHANGELOG.md` and the version in `Resources/Info.plist`.
2. Push a tag such as `v1.2.0`. GitHub Actions tests, builds and drafts a release.
3. Download the draft's `.dmg`, try it, then publish.

Releases are signed ad hoc. To sign with a Developer ID, set `CODESIGN_IDENTITY` when running
`scripts/package.sh`; notarising is not set up yet.
