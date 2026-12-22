# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# Shared by release-version.sh, which sources it (Fire's release-notes.sh is not used here: the release body is GitHub's generated notes): what a release tag is, how tags order, and how a
# Conventional Commit subject and a breaking-change footer read. Change them here, together with release.yml's tag check.

# vMAJOR.MINOR.PATCH, MINOR and PATCH 0 to 999, no leading zeros, optionally -alpha.N, -beta.N or -rc.N (N 0 to 29).
# Groups: 1 MAJOR, 2 MINOR, 3 PATCH, 5 stage, 6 N.
release_tag_re='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})(-(alpha|beta|rc)\.(0|[1-9]|[12][0-9]))?$'

# A Conventional Commit subject: 1 type, 3 scope, 4 `!`, 5 summary.
subject_re='^([A-Za-z]+)(\(([^)]*)\))?(!)?:[[:space:]]+(.+)$'
footer_re=$'(^|\n)BREAKING[ -]CHANGE:'

# Prints a key that orders release tags by semantic version with a plain string comparison: zero-padded MAJOR MINOR
# PATCH, then stage (alpha 0, beta 1, rc 2, final 3), then N. Not git's --sort=-v:refname, which ranks v1.0.0-beta.1
# above v1.0.0. Prints nothing for a tag that is not a release tag.
release_tag_key() { # <tag>
  [[ "$1" =~ $release_tag_re ]] || return 0
  local stage
  case "${BASH_REMATCH[5]}" in alpha) stage=0 ;; beta) stage=1 ;; rc) stage=2 ;; *) stage=3 ;; esac
  printf '%09d.%09d.%09d.%d.%02d' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "$stage" \
    "${BASH_REMATCH[6]:-0}"
}
