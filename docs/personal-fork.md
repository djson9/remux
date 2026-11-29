# Personal Remux fork

The fork is [djson9/remux](https://github.com/djson9/remux), based on
[h3nock/remux](https://github.com/h3nock/remux). The MIT license and upstream
history are preserved. `origin` points to the fork and `upstream` to the original.

The app is named **Remux Dev** and uses `com.davidjson.remux`, so it can coexist
with upstream Remux. The OTA installer uses the built app's display name.
`project.yml` remains the source of truth for the checked-in Xcode project.
Use XcodeGen 2.46.0 and Xcode 26.3 or a compatible newer toolchain.

## Build and release

CI runs on the existing Middesk infrastructure using repository-scoped
`middesk-linux` and `middesk-macos` runners. Mac builds use four compiler jobs.
Pull requests from other repositories do not run on these personal runners.
The fast `CI` workflow runs script and site checks on an always-on runner; the upstream unit tests and UI checks run in `App tests`.

After `App tests` passes on a main push, `iOS private OTA` builds the exact tested commit
and publishes it. A manual workflow dispatch on main can also release a build.
Releases are serialized. Build numbers combine the workflow run number and
attempt (`run number × 100 + attempt`), so a failed release can be retried.

The release calls the pinned shared Apple signing lane in a GUI launchd session.
The host must already have the approved Apple Development identity, compatible
profile, and protected signing policy. The lane verifies the app, nested code,
bundle identifier, entitlements, profile expiration, and device membership before
the release script packages or publishes anything. No provisioning or certificate
creation/revocation is performed.

The shared tools are installed as an immutable Git checkout at
`~/.local/share/apple-signing-tools/<SHA>`, matching
`.apple-signing-tools-version`. The host supplies Ruby 3.2.2 at its existing
rbenv path. The public repository contains no signing keys or credentials.

Repository variables configure the host:

| Variable | Meaning |
| --- | --- |
| `IOS_DEVELOPER_DIR` | Installed Xcode Developer directory |
| `IOS_DEVICE_UDID` | Registered phone required in the existing profile |
| `IOS_PROFILE_UUID` | Existing wildcard development profile UUID |
| `OTA_BASE_URL` | Private HTTPS installer origin |

The installer is [Remux OTA](https://jays-mac-mini.tailade3f5.ts.net:8473/latest/).
Open it in Safari while connected to Tailscale. The signed IPA and manifest live
under immutable build-number directories in `/Volumes/T4/ota/remux-ios-ota` on the Mac mini,
which is also the release runner.
The publisher checks the served IPA's SHA-256 before exposing the latest page.
The latest manifest also points to the immutable IPA, keeping upgrades coherent.
Private signing receipts and packages are retained under `~/.local/share/remux/releases/` on
the runner, and each published release includes its receipt and source metadata.

## Action Button recording

Open a session in Remux Dev once. On your iPhone, go to **Settings → Action
Button → Shortcut**, choose **Remux Dev**, then **Record in Composer**.
The shortcut opens the current session's composer and starts the existing
on-device dictation. A cold launch resumes the most recently used saved session.
Microphone and speech permissions are requested normally on first use.
If no session has been configured, the app asks you to open one first.

Press the Action Button again to stop recording and keep the completed transcript
in the composer. Another press can start a new recording. Pressing while dictation
is still starting cancels startup; pressing while the final transcript is arriving
leaves it to finish. The existing shortcut assignment keeps working after updates.

The same entry point is available at `remuxdev://record`. Pending requests are
cancelled when the app enters the background. The normal on-screen stop and
cancel controls remain available. CI checks current-session and cold-launch
start/stop flows with the debug dictation backend; the physical button assignment
is made in iPhone Settings.

After a successful **Send**, the composer and software keyboard both close.
Rejected sends keep the draft available. If the text was pasted but Enter could
not be confirmed, the composer stays open with the existing delivery status.

## Dictation engines

Choose **Settings → Dictation → Parakeet**, then tap **Download / Load Parakeet**.
Remux uses the same setup as [ACP Web's LocalDictationKit](https://github.com/djson9/acp-web/blob/94c0e6f01979150adb9cc4d5028c399ce32bc4e5/ios/LocalDictationKit/Sources/LocalDictationKit/FluidAudioBackend.swift): FluidAudio 0.15.5,
Parakeet TDT v2, INT8 encoder, all Core ML compute units, and fresh decoder state
per utterance. The English model downloads about 487 MB once into Remux's own
cache. Audio stays on the device and transcription works offline after setup.
The composer microphone and existing Action Button shortcut use the selected
engine on their next recording. Stop recording to receive the Parakeet transcript.

Apple remains the default and can be selected again at any time. Recording never
initiates a model download; missing models direct you to Settings. Download/load
failures can be retried there. Cached models preload when the composer prepares;
backgrounding and memory warnings release idle model memory. Recording uses the
existing capture/drain implementation and a temporary file removed on completion
or cancellation. Switching engines preserves composer text and attachments.

## Terminal tap keyboard setting

In **Settings → Keyboard**, turn off **Show keyboard on terminal tap** to use
terminal mouse clicks without raising the keyboard. Pane selection and clicks
still work, and the toolbar keyboard button opens the keyboard when you need it.
This preference is saved and applies immediately to open sessions. It defaults
to on for new installs and existing settings.

Each card in **Windows** has a settings menu: **Use Default**, **Show on Tap**,
or **Keep Hidden**. This overrides the global default for that tmux window.
The override is saved as the window's `@remux-dev-tap-keyboard` option, so it
survives reconnects and renaming and disappears when the window is closed.
Use Default removes the override. Other Remux Dev clients attached to the same
window share its override; each client's global default remains local.

## Links to a pane

Open **Panes → Copy Link** to copy the current pane's link. Put it behind a
button or link on a mobile page. Tapping it opens the saved session and selects
its window and pane. Press the Action Button to start recording there.

The address uses tmux's `session:window.pane` syntax:

```text
remuxdev://open?server=example.com&target=work:2.1
```

`server` identifies an existing saved connection by its UUID or unique hostname.
`target` is URL-encoded tmux target syntax; the example selects session `work`,
window index 2, pane index 1. Numbers follow tmux's indexes. Copy Link uses stable
IDs, such as `=work:@17.%42`, so reordering or renaming windows preserves the
destination. A literal `%` must be encoded as `%25`; Copy Link handles encoding.

Links work from a cold launch and while another session is open. They select a
destination without starting the microphone. An Action Button request made
while navigation is pending waits for that pane to become ready. Missing targets
show an error; links do not create missing sessions or saved server connections.
Pane and window IDs last for the current tmux server lifetime.

## Window ordering

In **Windows**, long-press any card to enter editing mode. Drag a card onto
another to insert it at that position. Tap **Done** to return to selecting
windows. Every card shows its existing removal button while editing; removal
still asks for confirmation. VoiceOver offers Reorder Windows, Move Earlier,
and Move Later actions.

Tap a card's **pencil** button in editing mode to rename it. The name field
starts with the current name; **Save** updates that tmux window, while **Cancel**
keeps its existing name. Blank names are disabled. Renames survive reconnects
and preserve window order, panes, selection, and per-window keyboard settings.
VoiceOver also offers a Rename Window action.

Ordering changes tmux's window order, so it survives reconnects and appears on
other clients. Window identities, panes, and keyboard preferences
stay attached to the same window. The active window is restored by identity
after the move because tmux can otherwise change selection while shifting
indices. Server errors use the existing picker error banner; the grid follows
the confirmed server topology.

## Local validation

```sh
python3 -m unittest discover -s scripts/ios -p 'test_*.py'
bash -n scripts/ios/build-signed.sh
scripts/test_install_authorized_key.sh
scripts/fetch_ghosttykit.sh
xcodegen generate
xcodebuild build -project Remux.xcodeproj -scheme Remux \
  -configuration Release -destination 'generic/platform=iOS' \
  -jobs 4 CODE_SIGNING_ALLOWED=NO
```

The fork includes a small Swift 6 compatibility fix: prewarm tracing calls hop
directly to their MainActor method, avoiding an unnecessary closure capture of
the detached task's weak reference. Prewarm scheduling behavior is preserved.

Composer teardown uses a plain resource owner to cancel tasks and clean staged
attachments. This avoids the isolated-deinitializer runtime crash reproduced by
the synchronous composer tests on iOS 26.2. The matching Swift runtime issue is
[swiftlang/swift#88036](https://github.com/swiftlang/swift/issues/88036).
The existing synchronous tests remain enabled, alongside a staged-file cleanup
regression test. Upgrading Xcode alone would not fix older supported iOS runtimes.
