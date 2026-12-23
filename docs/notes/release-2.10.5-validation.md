# RemCTL 2.10.5 release validation

RemCTL 2.10.5 makes Terminal find `remctl` after a new install. The release was built from commit `74b57a9`.

## What was wrong

The installer puts `remctl` in `~/bin`. A new Mac's PATH doesn't have that folder, so `remctl today`, the command setup suggests, gave "command not found". AI apps were fine, because they get the full path. Installed from the public 2.10.4 disk image into an empty home folder, `remctl` in a new login zsh exits 127.

## What changed

- **The question.** Guided setup asks 'Add remctl to Terminal's PATH?' when the folder isn't on PATH and the login shell's profile doesn't already add it. A yes, or `--add-to-path`, appends a comment and one line after the install has succeeded. `--non-interactive` never asks.
- **The line.** It puts the folder last, because MailCTL installs `~/bin/mail`. zsh gets it in `${ZDOTDIR:-$HOME}/.zprofile`. bash gets it in the first of `.bash_profile`, `.bash_login`, and `.profile` that exists, because a new `.bash_profile` would stop bash reading the others. fish gets `fish_add_path --path --append` in its own `conf.d/remctl.fish`; `fish_add_path --global` puts the folder first, even with `--append`.
- **Setup's hints.** `onboard`, `setup`, and `doctor` use the same check. Until Terminal can find `remctl`, setup's suggested commands use its full path.
- **Uninstall.** The two lines are removed only if nothing else is in the commands folder, because MailCTL and PhotoCTL share it.

MailCTL and PhotoCTL follow the same rules.

## Regression checks

- Six new tests: three in `test_runtime.py`, one in `test_cli.py`, and two in `test_install_lifecycle.py` that install and uninstall in a throwaway home.
- Full suite on `74b57a9`, split into parallel processes: 1,044 tests, 7 skipped, 0 failures. The UI tests and `tsc` pass.

## Review

GPT-6.1 Sol reviewed `3620678`, including the signed build. Two findings:

| Finding | Decision |
| --- | --- |
| An existing `export PATH=~/bin:$PATH` wasn't recognized, so a second line was added | Fixed. A quoted `"~/bin"` still doesn't count, because zsh doesn't expand it. |
| If the profile had no newline at the end, uninstalling leaves one | Not changed. It has no effect on the shell. |

PhotoCTL's review found that fish reads `$XDG_CONFIG_HOME/fish` when that is set; that is fixed here too. A second reviewer checked both fixes on `74b57a9` and found nothing.

## Checks on the disk image

Each ran from the notarized, quarantined disk image on macOS 27.2, with its own empty home folder and a new Mac's PATH.

| Check | Result |
| --- | --- |
| Say yes | A new login zsh finds and runs `remctl`; `mail` is still `/usr/bin/mail`, with another `mail` in the folder |
| Say no | The profile is unchanged; the printed full path runs; the printed line works when added by hand |
| Install twice | The second install doesn't ask; one line |
| `--non-interactive` | Never asks; adds the line only with `--add-to-path` |
| Oh My Zsh's commented-out line | Doesn't count as set up |
| Uninstall | The line stays with another file in the folder, and goes without one |
| Upgrade 2.10.4 in `.local/bin` | Keeps the folder; a new login zsh finds `remctl` |
| Say no to every AI app | RemCTL is installed and runs; every suggested command is typeable |
| bash and fish 4.10 | Both find `remctl`, `mail` is unchanged, and uninstall removes only RemCTL's lines |

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `5e12d1df-fa42-4ddd-85ff-061d9924d30c` — Accepted |
| Disk image submission | `4126a033-e2b9-43a2-9763-ebd32a78fa8e` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `ddd221fdd4a46693941d421efbd38d0e66f05cc8833a0790c2de88cd4c4638c8` |
| Release host CDHash | `9fcb2bd24d58779f37cda3cf63f257d305b98fe4` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.10.1's through 2.10.4's, so updating from any of them doesn't ask for an administrator password.

## Coverage limits

This release wasn't installed on a working Mac. The disk image checks use the installer's test mode, which doesn't start the background service, so guided setup was run separately with its permission step replaced. **Install RemCTL** wasn't double-clicked, and nobody has tried this on a new Mac.

## Publication

Published on December 23, 2026. The `v2.10.5` tag points to the build commit `74b57a9`; these notes were added after it. The [public release](https://github.com/viticci/remctl/releases/tag/v2.10.5) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 match the verified build, its stapled ticket validates, a quarantined copy passes Gatekeeper as Notarized Developer ID, and the "say yes" check passes from it.
