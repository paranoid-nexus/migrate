#!/usr/bin/env bash
# Usage: org2nexus.sh <source-org> <dest-org>
#   default   : preview only, changes nothing
#   GO=1      : create missing repos and push (branches are FORCE pushed)
#   RENAME=1  : also rename octavi->nexus inside history (needs ~/octavi2nexus.sh)
#   ONLY=name : just this source repo
#   SKIP="a b": leave these destination repos alone
set -uo pipefail
SRC=${1:?usage: org2nexus.sh <source-org> <dest-org>}
DST=${2:?usage: org2nexus.sh <source-org> <dest-org>}
REWRITE=${REWRITE_SCRIPT:-$HOME/octavi2nexus.sh}
WORK=$(mktemp -d "$HOME/org2nexus.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT

ren() { printf %s "$1" | sed 's/OCTAVI/NEXUS/g; s/Octavi/Nexus/g; s/octavi/nexus/gI'; }

list=$(gh repo list "$SRC" --limit 1000 --json name,visibility \
       --jq '.[] | "\(.name) \(.visibility)"') || exit 1
failed=()

move() {
  local name=$1 vis=$2 new=$3 dir="$WORK/repo.git" def
  rm -rf "$dir"
  if [[ ${RENAME:-0} == 1 ]]; then
    bash "$REWRITE" "https://github.com/$SRC/$name.git" "$dir" </dev/null || return 1
  else
    git clone --mirror "https://github.com/$SRC/$name.git" "$dir" || return 1
  fi
  [[ -n $(git -C "$dir" for-each-ref refs/heads) ]] || { echo "empty, skipped"; return 0; }

  local created=0
  if ! gh repo view "$DST/$new" </dev/null >/dev/null 2>&1; then
    gh repo create "$DST/$new" "--${vis,,}" </dev/null || return 1
    created=1
  fi
  local url="https://github.com/$DST/$new.git"
  git -C "$dir" push "$url" '+refs/heads/*:refs/heads/*' || return 1
  git -C "$dir" push "$url" '+refs/tags/*:refs/tags/*' || echo "WARNING: some tags not pushed"
  if (( created )); then
    def=$(git -C "$dir" symbolic-ref --short HEAD)
    gh repo edit "$DST/$new" --default-branch "$def" </dev/null || echo "WARNING: set default branch by hand"
  fi
}

while read -r name vis; do
  [[ -n $name ]] || continue
  [[ -z ${ONLY:-} || $name == "$ONLY" ]] || continue
  if [[ ${KEEPNAMES:-0} == 1 ]]; then new=$name; else new=$(ren "$name"); fi
  [[ " ${SKIP:-} " == *" $new "* ]] && { echo "skip $new"; continue; }
  echo "== $SRC/$name -> $DST/$new (${vis,,})"
  [[ ${GO:-0} == 1 ]] || continue
  move "$name" "$vis" "$new" || failed+=("$name")
done <<< "$list"

[[ ${GO:-0} == 1 ]] || echo "Preview only. Run with GO=1 to do it."
(( ${#failed[@]} )) && { printf 'FAILED: %s\n' "${failed[@]}"; exit 1; }
exit 0
