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

On the first link after backgrounding, Remux asks the existing tmux client to
resolve the pane. A reply within 300 ms lets it reuse the connection. If output
is backed up or the client is disconnected, Remux reattaches for a fresh
snapshot and lets the old channel drain offscreen. Ordinary foregrounding
and subsequent links skip this check.

For links with stable IDs, Remux holds the linked pane’s last rendered frame
in memory during the refresh, when available. An “Updating” badge appears
after 450 ms. The frame is released when the live pane is ready, the link
fails, or navigation is cancelled.

## GhosttyKit

Remux keeps [one patch](../scripts/ghosttykit/pane-startup.patch) against the
[Remux Ghostty fork](https://github.com/h3nock/remux-ghostty). On attach,
Ghostty requests the active pane’s captures first. Sessions with up to eight panes use one
group. Larger sessions start with the active pane alone and load up to eight
more after each group completes. Each batch checks the current selection and
skips closed panes. A switch can still wait for a batch already in flight.

Run `scripts/fetch_ghosttykit.sh` for local development and CI. A cache miss
requires Zig 0.16.0 and the Xcode Metal toolchain. The script checks out the
pinned commit without tags, applies the patch, then builds and verifies
ReleaseFast. The source revision, Zig version, patch and build script determine
the cache key. On the mini, builds live in `/Volumes/T4/Caches/remux-ghosttykit`.
`--verify` checks the installed files. `--force` replaces a local development
build with the pinned build.

### Updating GhosttyKit

Update `source_ref` in [the fetch script](../scripts/fetch_ghosttykit.sh) to
the commit behind the new Remux GhosttyKit release. From the Remux root,
use the same checkout and patch step as CI to test the update. The checkout
omits tags because Ghostty expects semantic versions and the framework uses
dates. On the mini, the script also points Xcode at the Metal tools on T4.

```sh
export TMPDIR=/Volumes/T4/tmp ZIG_GLOBAL_CACHE_DIR=/Volumes/T4/Caches/zig
export PATH="/Volumes/T4/Toolchains/zig-aarch64-macos-0.16.0:$PATH"
src="$(scripts/fetch_ghosttykit.sh --source)"
(cd "$src" && zig build test -j4 -Demit-macos-app=false -Dtest-filter=remux.tmux)
```

If applying the patch fails, use the checkout path printed by the script.
If the patch needs changes, edit `src/remux/tmux/viewer.zig` in that checkout,
rerun the tests, then regenerate the patch with
`git -C "$src" diff -- src/remux/tmux/viewer.zig > scripts/ghosttykit/pane-startup.patch`.
Run the fetch script and its verification before building the app.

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
