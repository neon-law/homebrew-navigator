#!/usr/bin/env bash
#
# Point both Homebrew formulas at a `YY.M.D` release published to the public
# Navigator repository, `neon-law/navigator`.
#
#   scripts/bump.sh 26.8.17
#   scripts/bump.sh 26.8.20-hotfix.4
#   scripts/bump.sh 26.9.4-rc.1
#   scripts/bump.sh 26.12.7 navigator scorpio
#
# Formula names after the tag limit the bump to those formulas; with none, all
# three move. Navigator builds the macOS `hudson` archive only for a release
# dated on a Sunday, so every other release dispatches `navigator scorpio` and
# `hudson.rb` stays on the last Sunday's release.
#
# `neon-law/navigator` is public and its own Release carries the archives, so
# this script digests and the formula downloads straight from there. Nothing is
# mirrored onto this tap any more: `deploy.yml` attaches the archives to its own
# Release and then dispatches the tag here.
#
# Each formula carries digests for its published platforms. Navigator and
# Hudson support Apple silicon macOS and x86_64 Linux. Scorpio supports x86_64 Linux.
#
# EVERY SHAPE NAVIGATOR PUBLISHES IS ACCEPTED: an ordinary `YY.M.D`, a same-day
# `YY.M.D-hotfix.N`, and a `YY.M.D-rc.N` release candidate. Navigator publishes
# the same three archives for all three, and this formula holds exactly one
# version, so the version it holds must be the newest build that exists rather
# than the newest of a particular shape. Refusing hotfixes is what left `brew
# install` serving a 404 for days while three ordinary releases in a row failed
# their end-to-end gate, and refusing release candidates is what failed the bump
# for `26.8.30-rc.1` and again for `26.9.4-rc.1`.
#
# A RELEASE CANDIDATE IS A PUBLISHED BUILD LIKE ANY OTHER. It cleared the same
# KIND gate, it carries the same three artifacts, and it is the newest thing a
# reader can install. What "candidate" buys is a flagged GitHub Release, which
# keeps it off the front-page download; `brew` resolves one version and needs
# that version to be the newest good build, so it follows this one too.
#
# WHICH IS WHY `version_scheme` MOVES. Homebrew's comparator is not semver: it
# orders `26.8.20-hotfix.4` ABOVE `26.8.20`, the reverse of the semver §11.3
# ranking Navigator's release tags are built on. So walking this formula from a
# hotfix to its own base version looks to `brew` like a DOWNGRADE — it reports
# the installed keg as current and never upgrades it. `version_scheme` is the
# mechanism Homebrew provides for exactly this (a higher scheme is newer than
# any lower-scheme keg regardless of version), and this script increments it
# whenever the new tag does not sort strictly above the outgoing one. Every bump
# is therefore an upgrade, whatever the shape of either tag.
#
# A RELEASE CANDIDATE NEEDS NO SUCH RESCUE, and that is worth saying because it
# is the reason `-rc.N` costs nothing to follow. `rc` is one of the four tokens
# Homebrew's comparator knows as a prerelease, so it ranks `26.9.4-rc.1` BELOW
# `26.9.4` and above `26.9.3` — semver's own order. `hotfix` is not one of them;
# it is an ordinary string token, which is the whole reason the scheme has to
# move for those. The check below asks `brew` either way rather than reasoning
# from that, so an rc simply never trips it.
#
# THE DIGESTS ARE COMPUTED FROM THE BYTES, NEVER COPIED FROM A RELEASE PAGE.
# A sha256 in a formula is the only thing standing between a reader and a
# substituted binary, so it is derived here by downloading the artifact this
# formula will tell every user to download.
#
# The formula's STRUCTURE is hand-maintained and this script must not invent
# it: it patches anchored lines in place and then asserts the result, so a
# structural edit that breaks the patch fails loudly instead of committing a
# formula with a stale digest.
set -euo pipefail

readonly REPO="neon-law/navigator"
readonly FORMULA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/Formula"

if [[ "$#" -lt 1 ]]; then
    echo "usage: scripts/bump.sh <YY.M.D> [navigator] [hudson] [scorpio]" >&2
    exit 2
fi
readonly TAG="$1"
shift
formulas=("$@")
if [[ "${#formulas[@]}" -eq 0 ]]; then
    formulas=(navigator hudson scorpio)
fi
for name in "${formulas[@]}"; do
    case "${name}" in
        navigator | hudson | scorpio) ;;
        *)
            echo "bump: '${name}' is not a formula this tap publishes" >&2
            exit 2
            ;;
    esac
done

# The same shape `deploy.yml`'s `release-version` job validates, character for
# character: two-digit year, unpadded month and day, and an OPTIONAL unpadded
# `-hotfix.N` or `-rc.N` prerelease. A tag of any other shape names no release,
# so composing URLs from it would only produce four 404s and a confusing failure
# three steps later. Keeping this identical to the publisher's regex is what
# makes "the tag exists" and "this script accepts it" the same question.
if ! printf '%s' "${TAG}" |
    grep -Eq '^[0-9]{2}\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)(-(hotfix|rc)\.(0|[1-9][0-9]*))?$'; then
    echo "bump: '${TAG}' is not a YY.M.D, YY.M.D-hotfix.N, or YY.M.D-rc.N release version" >&2
    exit 2
fi

workdir="$(mktemp -d)"
trap 'rm -rf "${workdir}"' EXIT

# Download and digest one artifact. `--fail` is load-bearing: without it curl
# writes GitHub's 404 page to the file and happily digests THAT, producing a
# formula that installs cleanly right up until someone runs it.
digest() {
    local url="$1" name="$2"
    curl --fail --silent --show-error --location \
        --output "${workdir}/${name}" "${url}"
    shasum -a 256 "${workdir}/${name}" | cut -d' ' -f1
}

# Prepare and verify all three formulas before replacing either one.
bump_formula() {
    local name="$1"
    local formula="${FORMULA_DIR}/${name}.rb"
    local platforms=("${@:2}")
    local sha_macos="" sha_linux="" old old_scheme scheme escaped escaped_tag schemes urls digests
    local platform archive url checksum line expected

    echo "==> digesting ${REPO} ${name} ${TAG}"
    for platform in "${platforms[@]}"; do
        archive="${name}-${TAG}-${platform}.tar.gz"
        url="https://github.com/${REPO}/releases/download/${TAG}/${archive}"
        checksum="$(digest "${url}" "${archive}")"
        if [[ "${name}" != navigator ]]; then
            curl --fail --silent --show-error --location \
                --output "${workdir}/${archive}.sha256" "${url}.sha256"
            (cd "${workdir}" && shasum -a 256 -c "${archive}.sha256")
        fi
        case "${platform}" in
            macos) sha_macos="${checksum}" ;;
            linux) sha_linux="${checksum}" ;;
        esac
        echo "    ${platform}  ${checksum}"
    done

    # The version currently in the formula, read from the file rather than passed
    # in, so a re-run against an already-bumped formula is a no-op instead of a
    # corruption.
    old="$(sed -n 's/^[[:space:]]*version "\(.*\)"$/\1/p' "${formula}")"
    if [[ -z "${old}" ]]; then
        echo "bump: ${formula} has no \`version \"...\"\` line — the formula shape moved" >&2
        exit 1
    fi

    # The scheme currently in the formula. Absent means 0, which is Homebrew's own
    # default for a formula that never declared one.
    old_scheme="$(sed -n 's/^[[:space:]]*version_scheme \([0-9]\{1,\}\)$/\1/p' "${formula}")"
    : "${old_scheme:=0}"

    # Does the new tag sort above the outgoing one BY HOMEBREW'S RULES? Not by
    # semver's, and not by this script's idea of either — `brew` is the program that
    # will decide whether a reader's `brew upgrade` moves, so `brew` is asked.
    # Re-implementing its comparator here is how the two would silently diverge.
    #
    # A re-run against an already-bumped formula is a no-op, so an unchanged version
    # leaves the scheme alone; incrementing it there would republish the same bytes
    # as an upgrade on every re-run.
    scheme="${old_scheme}"
    if [[ "${old}" != "${TAG}" ]]; then
        if brew ruby -e 'require "version"; exit((Version.new(ARGV[0]) <=> Version.new(ARGV[1])).to_i > 0 ? 0 : 1)' \
            "${TAG}" "${old}"; then
            echo "==> ${TAG} sorts above ${old} for brew; version_scheme stays ${scheme}"
        else
            scheme="$((old_scheme + 1))"
            echo "==> ${TAG} does NOT sort above ${old} for brew (a hotfix outranks its own base version there)"
            echo "    version_scheme ${old_scheme} -> ${scheme}, so \`brew upgrade\` still moves"
        fi
    fi

    # Every occurrence of the old version ON THE LINES THAT CARRY ONE: the `version`
    # line and both halves of each release-asset URL. Dots are escaped so `26.8.17`
    # cannot also match `26X8X17`.
    #
    # THE ADDRESSES ARE LOAD-BEARING, and a file-wide `s///g` is what taught that.
    # The formula's header comment explains `version_scheme` by naming the pair that
    # needs it — a hotfix and its own base version — and an unaddressed substitution
    # rewrote that prose on every bump, because the example WAS the formula's
    # outgoing version once. Several bumps later the comment claimed Homebrew ranks
    # `26.9.2` above `26.8.20`: still true, and no longer an explanation of
    # anything. Nothing failed; the file just stopped saying what it meant.
    #
    # Two `-e` addresses rather than one alternation: BSD `sed` has no `\|` in a
    # basic regular expression, and this script is run by hand on macOS as often as
    # it is run by the workflow on Linux.
    escaped="$(printf '%s' "${old}" | sed 's/\./\\./g')"
    sed \
        -e "/^[[:space:]]*version \"/ s/${escaped}/${TAG}/g" \
        -e "/^[[:space:]]*url \"/ s/${escaped}/${TAG}/g" \
        "${formula}" > "${workdir}/versioned.rb"

    # Write the scheme back. Patch the line if the formula already declares one,
    # otherwise insert it after `license` — which is where Homebrew's
    # `FormulaAudit/ComponentsOrder` cop expects it, so `brew style` stays green.
    # A scheme of 0 is Homebrew's default and stays unwritten: a formula carrying a
    # no-op `version_scheme 0` reads as though someone had a reason for it.
    if [[ "${scheme}" -ne 0 ]]; then
        if grep -q '^[[:space:]]*version_scheme [0-9]\{1,\}$' "${workdir}/versioned.rb"; then
            sed "s/^\([[:space:]]*\)version_scheme [0-9]\{1,\}$/\1version_scheme ${scheme}/" \
                "${workdir}/versioned.rb" > "${workdir}/scheme.rb"
        else
            sed "s/^\([[:space:]]*\)license \(.*\)$/\1license \2\n\1version_scheme ${scheme}/" \
                "${workdir}/versioned.rb" > "${workdir}/scheme.rb"
        fi
        mv "${workdir}/scheme.rb" "${workdir}/versioned.rb"
    fi

    # Each `sha256` line takes the digest of the artifact the `url` line ABOVE it
    # names. Matching on the URL rather than on position means reordering the
    # platform blocks cannot silently pair a digest with the wrong download.
    awk \
        -v macos="${sha_macos}" \
        -v linux="${sha_linux}" '
        /^[[:space:]]*url "/ {
            if ($0 ~ /-macos\.tar\.gz"$/)      { pending = macos }
            else if ($0 ~ /-linux\.tar\.gz"$/) { pending = linux }
            else                               { pending = "" }
            print; next
        }
        /^[[:space:]]*sha256 "/ && pending != "" {
            sub(/"[0-9a-f]*"/, "\"" pending "\"")
            print; pending = ""; next
        }
        { print }
    ' "${workdir}/versioned.rb" > "${workdir}/${name}.rb"

    # ---- assertions -----------------------------------------------------------
    # The patch is regex over a hand-maintained file. Everything below exists
    # because a silent partial patch publishes a formula that resolves — a URL for
    # one release carrying the digest of another — and Homebrew reports that as a
    # checksum mismatch on the USER's machine, not here.
    fail() { echo "bump: $1" >&2; exit 1; }

    # No leftover of the outgoing version on any line that carries one. Scoped to
    # the same `version` and `url` lines the substitution addressed: prose elsewhere
    # in the file is allowed to name an old release, and after the fix above it
    # keeps doing so on purpose.
    #
    # Checked against a copy with every occurrence of the NEW tag stripped out,
    # because an ordinary version is a prefix of both its own hotfix and its own
    # release candidate: bumping `26.8.20` to `26.8.20-hotfix.4` writes a correct
    # formula in which a bare `grep 26.8.20` matches on every patched line.
    # Stripping the new tag first makes the question the one actually worth asking —
    # is any `26.8.20` left that is not part of a `26.8.20-hotfix.4`?
    escaped_tag="$(printf '%s' "${TAG}" | sed 's/\./\\./g')"
    if [[ "${old}" != "${TAG}" ]] &&
        grep -E '^[[:space:]]*(version|url) "' "${workdir}/${name}.rb" |
            sed "s/${escaped_tag}//g" | grep -q "${escaped}"; then
        fail "the previous version ${old} still appears on a version or url line after the patch"
    fi

    grep -q "^[[:space:]]*version \"${TAG}\"$" "${workdir}/${name}.rb" ||
        fail "the \`version\` line was not updated to ${TAG}"

    # `version_scheme` is what keeps `brew upgrade` moving across a tag that sorts
    # backwards, so a patch that dropped it, duplicated it, or walked it BACKWARDS
    # would strand every installed keg — silently, and only on a reader's machine.
    schemes="$(grep -c '^[[:space:]]*version_scheme [0-9]\{1,\}$' "${workdir}/${name}.rb" || true)"
    if [[ "${scheme}" -eq 0 ]]; then
        [[ "${schemes}" -eq 0 ]] ||
            fail "scheme 0 is Homebrew's default and must stay unwritten, found ${schemes} \`version_scheme\` line(s)"
    else
        [[ "${schemes}" -eq 1 ]] ||
            fail "expected exactly 1 \`version_scheme\` line, found ${schemes}"
        grep -q "^[[:space:]]*version_scheme ${scheme}$" "${workdir}/${name}.rb" ||
            fail "the \`version_scheme\` line was not written as ${scheme}"
    fi
    [[ "${scheme}" -ge "${old_scheme}" ]] ||
        fail "version_scheme went backwards, ${old_scheme} -> ${scheme} — a lower scheme is OLDER than every installed keg"

    urls="$(grep -c '^[[:space:]]*url "' "${workdir}/${name}.rb")"
    digests="$(grep -c '^[[:space:]]*sha256 "' "${workdir}/${name}.rb")"
    [[ "${urls}" -eq "${#platforms[@]}" ]] || fail "${name}: unexpected URL count ${urls}"
    [[ "${digests}" -eq "${#platforms[@]}" ]] || fail "${name}: unexpected digest count ${digests}"

    while read -r line; do
        printf '%s' "${line}" | grep -q "${TAG}" ||
            fail "a url line does not name ${TAG}: ${line}"
        # And the same repository the digests above were taken from. These are two
        # independent literals — the downloads are composed from `REPO`, the formula
        # carries its own URLs, and this script only ever substitutes the VERSION —
        # so a repository that moves gets corrected in one and missed in the other.
        # Nothing fails when that happens: GitHub answers the old path with a 301
        # and `curl --location` follows it, so the digests still match and the
        # formula goes on telling readers to download from an owner it left. It
        # stays wrong until the redirect lapses, and then every install breaks at
        # once.
        printf '%s' "${line}" | grep -q "github\.com/${REPO}/" ||
            fail "a url line does not name ${REPO}: ${line}"
    done < <(grep '^[[:space:]]*url "' "${workdir}/${name}.rb")

    # The placeholder the formula ships with before its first bump, and the shape
    # any unpatched digest would keep.
    if grep -q 'sha256 "0\{64\}"' "${workdir}/${name}.rb"; then
        fail "a sha256 is still the all-zero placeholder — one url did not match a known artifact"
    fi

    for expected in "${sha_macos}" "${sha_linux}"; do
        [[ -n "${expected}" ]] || continue
        grep -q "sha256 \"${expected}\"" "${workdir}/${name}.rb" ||
            fail "the computed digest ${expected} did not reach the formula"
    done
}

for name in "${formulas[@]}"; do
    case "${name}" in
        navigator | hudson) bump_formula "${name}" macos linux ;;
        scorpio) bump_formula scorpio linux ;;
    esac
done
for name in "${formulas[@]}"; do
    cp "${workdir}/${name}.rb" "${FORMULA_DIR}/${name}.rb"
done
echo "==> ${formulas[*]} now point at ${TAG}"
