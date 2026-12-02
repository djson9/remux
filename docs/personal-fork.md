# Personal Remux fork

This fork follows h3nock/remux main (upstream currently distributes a TestFlight beta and has no stable release tags). The 2026-12-02 update incorporates upstream commit `336646dfd98e4d41e3d6676de3ee3ce9ca4c0a4b`, whose CI passed.

The only custom app feature retained is pane deep linking. The previous Action Button recording, Parakeet dictation, keyboard overrides, window dragging, and composer-send changes have been removed. Features independently present upstream retain their upstream behavior.

Compatibility adjustments support the release host’s Xcode 26.3: an eager array avoids an ambiguous lazy `filter` overload in `HerdrZoom`, and prewarm tracing directly awaits its MainActor method. Neither changes app behavior. Large upstream test expressions are split into explicitly typed steps for the same compiler. Composer teardown uses a plain cleanup owner to avoid the isolated-deinitializer runtime crash reproduced by the synchronous upstream tests on iOS 26.2; task cancellation and attachment cleanup remain intact.

The app remains **Remux Dev**, bundle ID `com.davidjson.remux`, to update existing installations and preserve saved connections. `project.yml` is the source of truth; generate with XcodeGen 2.46.0.

## Pane links

Open **Panes → Copy Link** to copy the current tmux pane. Links work from a cold launch or an open session:

```text
remuxdev://open?server=example.com&target=work:2.1
```

`server` is a saved connection UUID or unique hostname. `target` uses URL-encoded tmux `session:window.pane` syntax. Copy Link uses stable IDs such as `=work:@17.%42` (encode `%` as `%25`). IDs survive window reordering and renaming for the tmux server lifetime. Missing sessions or panes report an error; links never create sessions. Herdr sessions do not expose tmux pane links.

## Validation and OTA

App tests runs the upstream unit suite and deep-link regressions. Its successful main push gates the Forgejo OTA job. The manual iOS private OTA workflow is also available. CI validates the site and OTA scripts.

The existing pinned Apple signing lane verifies code signing, provisioning, bundle ID, entitlements, and registered-device membership. No certificates or profiles are created. Release build trees use `/Volumes/T4/tmp`; signed packages and receipts use `/Volumes/T4/remux/releases`; published builds use `/Volumes/T4/ota/remux-ios-ota`. Build numbers must exceed the currently published build. Publishing checks the served IPA checksum before updating latest.

[Install Remux Dev](https://jays-mac-mini.tailade3f5.ts.net:8473/latest/) in Safari with Tailscale connected.

```sh
python3 -m unittest discover -s scripts/ios -p 'test_*.py'
bash -n scripts/ios/build-signed.sh
scripts/test_install_authorized_key.sh
scripts/fetch_ghosttykit.sh --verify
xcodegen generate
```
