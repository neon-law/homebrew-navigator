# Homebrew Navigator

The Homebrew tap for the [Neon Law Navigator](https://www.neonlaw.com/navigator) CLI. The formula installs the
prebuilt archives attached to the Releases of [`neon-law/navigator`](https://github.com/neon-law/navigator), the
public source repository.

```bash
brew install neon-law/navigator/navigator
```

That one line taps this repository and installs `navigator`. Upgrades come with `brew upgrade navigator`, and the
formula is bumped automatically minutes after each Navigator release, so a `brew update && brew upgrade` is always
enough.

Install the Hudson operator CLI from the same tap:

```bash
brew install neon-law/navigator/hudson
```

Use the fully qualified name to select this formula. The release workflow updates all three formulas in one commit.
Upgrade Hudson with `brew upgrade neon-law/navigator/hudson`.

Install the Scorpio Ephemeris CLI on x86_64 Linux:

```bash
brew install neon-law/navigator/scorpio
```

## What you get

| Platform | How it installs |
| --- | --- |
| macOS, Apple silicon | Downloads the release archive. Seconds. |
| Linux, x86_64 | Downloads the release archive. Seconds. |
| macOS, Intel | Not supported — no prebuilt archive, and no source build (see below). |
| Linux, arm64 | Not supported — same reason. |

A Navigator release publishes prebuilt archives for two architectures — `macos-latest` is Apple silicon and the
container images are x86_64 Linux — so `Formula/navigator.rb` refuses cleanly on Intel macOS and arm64 Linux instead of
compiling. `.github/workflows/test.yml`'s `unsupported` job proves that refusal weekly.

**On macOS, Homebrew is the install path that works.** The released binary is unsigned and unnotarized, and Gatekeeper
blocks an unsigned Mach-O downloaded through a browser outright. Homebrew fetches with `curl`, which sets no
`com.apple.quarantine` attribute, so the same bytes run. Signing the release is still the right fix; this is what
stands in until it lands.

## How a release reaches this tap

1. Someone merges a `YY.M.D` version bump to `neon-law/navigator`'s `main` — or a `YY.M.D-hotfix.N` or
   `YY.M.D-rc.N` one is cut by hand.
2. That repository's `deploy.yml` proves the workspace, publishes the images, and builds the CLI and `navigator-lsp`
   archives, attaching them to its own GitHub Release.
3. Its `release-homebrew-tap` job then fires a `repository_dispatch` at this repository carrying the tag only.
4. [`.github/workflows/bump.yml`](.github/workflows/bump.yml) downloads each artifact **from the `neon-law/navigator`
   Release**, computes its sha256, verifies the published Hudson and Scorpio checksums, updates all three formulas, installs and tests them on the runner, and pushes them together.

**The digests are computed here, from the published bytes.** The dispatch carries a tag and nothing else. A payload
carrying digests would let a malformed dispatch pin the formula to bytes nobody verified, and it would mean this
repository could not repair itself from a bare tag.

**The formula follows the newest release of any shape**, including the two GitHub flags as prereleases — a same-day
`-hotfix.N` and a `-rc.N` release candidate. It holds one version and every `brew install` resolves to it, so that
version has to be the newest build that exists rather than the newest of a preferred shape; skipping one leaves `brew`
on whatever ordinary release last succeeded, with nothing to say so. A prerelease is still not the front-page download
on GitHub — only `brew` follows it there.

### Bumping by hand

Both halves work standalone. Run the workflow from the Actions tab (`bump` → *Run workflow* → the tag), or locally:

```bash
scripts/bump.sh 26.8.17
scripts/bump.sh 26.9.4-rc.1
scripts/bump.sh 26.12.7 navigator scorpio
```

Formula names after the tag limit the bump to those formulas. Navigator builds the macOS `hudson` archive only for a
release dated on a Sunday, so every other release dispatches `navigator scorpio` and `hudson` stays on the last Sunday's
release.

The script patches anchored lines and then asserts the result — a structural edit to the formula that breaks the patch
fails loudly rather than committing a formula whose URL and digest describe different releases. Edit the formula's
structure freely; the five values it moves are not yours to hand-edit.

## Testing

[`.github/workflows/test.yml`](.github/workflows/test.yml) installs and tests the formula on every push and pull
request for the two prebuilt platforms, and weekly confirms the other two still refuse to install rather than silently
trying to build something. All four runner classes are free for public repositories.

The weekly run also checks that the formula still points at the newest Navigator release. Every other job proves the
formula it finds installs; none of them notices when the bump stops running, which is how `brew install` came to serve
a version two releases behind for three days.

## Licence

The installed Navigator CLI is licensed under **MIT OR Apache-2.0**. Choose either license when using or
redistributing it; third-party components retain their own terms. `navigator --license` prints the embedded first-party
licenses and notices, and `navigator --third-party-notices` prints dependency notices.

The formula installs Navigator's `LICENSE`, `LICENSE-MIT`, `LICENSE-APACHE-2`, and `NOTICE` from its release archive in
the keg prefix. These files describe the CLI, separately from this tap's own license.

This tap's own terms are its [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE) — the instrument, and the Firm's account of
how it applies. `NOTICE` is where the Licensed Work here is identified as the tap rather than the binary.

**What you may run without a commercial licence is pinned in `LICENSE` itself**, in the Additional Use Grant, whose
terms apply to this tap. You may operate the Licensed Work anywhere,
the cloud included, to evaluate, develop against, test, or demonstrate it, for so long as nothing relies on the
result — the test is reliance, not where the software runs. **This tap adds one sentence: installing and updating
Navigator by means of it is granted outright**, relied upon or not, which is what stops the install path we recommend
from being the one that needs a licence.

Beyond that grant, the Firm's reading of what counts as production use lives in [`NOTICE`](NOTICE), where it binds
nobody — deliberately, because BUSL's second covenant permits only a grant that adds permission in that slot.

Copyright (C) 2026 **Shook Law PLLC**.

The NEON LAW marks are reserved — BUSL grants rights in copyright, not in trademarks, so nothing in `LICENSE` reaches
the name. Outside contributions are currently closed; reach the maintainers at <contact@neonlaw.org>.
