# RemCTL 2.7.2 release validation

RemCTL 2.7.2 fixes the reminders widget in dark Claude desktop (#85), fixes three older widget layout and theme bugs, makes source builds reuse one signed Python runtime, and ships the new icon. The release was built from commit `408817b`.

## What changed

- The widget declares `color-scheme` on `:root` only: `light dark` by default, and `dark` or `light` when the host reports a theme (`data-rw-theme` on the root). Chromium paints an opaque canvas behind an iframe whose root scheme differs from the embedding element's, and the widget used to declare its scheme on `.rw` and `.rw-waiting`, below the root, which left a white box in dark hosts. The table header lost its own background.
- `.rw-link` resets button styling (no background, border, or padding, left-aligned text), so hosts that open links for the widget show a plain link instead of a full-width gray button.
- The Rename label is a flex item that can shrink (`flex: 0 1 260px; min-width: 0`) and its input fills it (`width: 100%; min-width: 0`), so the field no longer runs under its button.
- When a later host context has no theme, the widget removes `data-rw-theme` and falls back to `light dark`.
- Source builds cache one signed Python runtime per Python release and certificate in `.build/downloads/runtimes` (from `0245c82` and `3286d84`).
- The new icon (from `1cc10a0`).
- The workspace bundle was rebuilt from the lockfile with `npm ci`. Its minified names differ from the 2.7.1 bundle, which had been built from a `node_modules` that didn't match the lockfile.

## Widget checks

Claude desktop 7.37095.0 sends `hostContext.theme` and its style variables as `light-dark()` pairs, and `prefers-color-scheme` inside the widget follows Claude's theme. The shipped 2.7.1 widget showed a white box in Dark; the fixed widget rendered transparent and readable in Dark and Light. Claude's theme was set back to System afterwards.

A headless Chromium harness ran 72 host combinations (host theme, host scheme, system appearance, embedding background). Unreadable cases went from 18 to 6; the remaining 6 are hosts that paint dark without declaring a scheme or theme, and they're identical before and after. The same harness reproduced the button-styled link, the Rename overlap, and the stale theme on 2.7.1, and showed all three fixed at widget widths from 200 to 900 pixels.

`test_color_scheme_is_declared_on_the_root_only` fails on the 2.7.1 widget and passes on 2.7.2.

## Regression checks

- Full suite on the M5 Ultra after the version bump: 992 tests, OK, 6 skipped.
- UI type check and interaction contracts pass.

## Review

Gemini 4 Neon (high thinking) and Muse Wonder Full (high reasoning) reviewed the #85 fix and then the three older widget fixes. Both first-round reviewers noted one accepted trade-off: a host with no theme and no declared scheme on a dark Mac now shows a readable dark box instead of blending into a light page. Claude never does this, and avoiding it would bring back a white flash before the widget starts. The second round found no Important issues. Neon's one nit, the link's text centred when it wraps, was fixed with `text-align: left`.

## Installed acceptance

This Mac was reinstalled from source with its Developer ID identity and existing protected Python, so no administrator password was needed. `remctl --version` reports 2.7.2, and doctor reports zero failures and two warnings. The installed widget's SHA-256 matches the tested file (`d384213e…`). The installed host's CDHash is `6ab83990657e1242c4c73183b0ec12b332f07baf`. The Claude Code plugin updated from 2.7.1 to 2.7.2, and the Codex plugin cache is at 2.7.2.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated. A quarantined copy of the disk image passes Gatekeeper as Notarized Developer ID, and so do both apps inside it.

| Artifact | Verification value |
| --- | --- |
| App submission | `6929a6a4-54b2-4455-8a4e-2b94ffeecf1b` — Accepted |
| Disk image submission | `8f79b288-7bd5-4de6-b66a-8297ea037172` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `195c38be84b506498c38476ed06f241bab61709fd21784d14ebdcf570e53f751` |
| Release host CDHash | `3d308f4693af2bd697f6b34e1b7ee13726d12ec0` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `e27e0d8bcdbb16307db2bbb23927944a10af7f4c3096544b8004c48840223a34` |

The runtime ID differs from 2.7.1's because this was the first release build with the runtime cache, so people updating from the download are asked for their administrator password once. Later release builds with the same Python and certificate reuse this runtime.

## Coverage limits

The link and Rename fixes were checked in the Chromium harness, not by clicking in Claude desktop. The widget wasn't checked in ChatGPT or Codex. The disk image's own runtime wasn't installed on this Mac, because that needs an administrator password.

## Publication

Published on December 1, 2026. The `v2.7.2` tag points to commit `a8f1b13`, which adds the release notes and this validation on top of the build commit `408817b`; the disk image was built from `408817b`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.7.2) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`195c38be84b506498c38476ed06f241bab61709fd21784d14ebdcf570e53f751`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. `scripts/download_release.sh --dry-run` also verified it.
