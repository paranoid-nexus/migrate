#!/usr/bin/env bash
# Usage: ./octavi2nexus.sh <repo-url-or-path> [output-dir]
# Rewrites a FRESH mirror clone. The original is not touched and nothing is pushed.
set -euo pipefail

SRC=${1:?usage: $0 <repo-url-or-path> [output-dir]}
OUT=${2:-nexus-rewrite.git}

git filter-repo --version >/dev/null 2>&1 || { echo "Install: pip install git-filter-repo"; exit 1; }
[ -e "$OUT" ] && { echo "$OUT already exists"; exit 1; }
git clone --mirror --no-local "$SRC" "$OUT"
cd "$OUT"

# Case-preserving replace. Copyright and credit lines are left as they are.
COMMON='
def sub(data):
    if not re.search(rb"(?i)octavi", data): return data
    def case(m):
        w = m.group(0)
        if w.isupper(): return b"NEXUS"
        if w[:1].isupper(): return b"Nexus"
        return b"nexus"
    keep = re.compile(rb"copyright|@author|^\s*[\w-]+-by:", re.I)
    return b"".join(l if keep.search(l) else re.sub(rb"(?i)octavi", case, l)
                    for l in data.splitlines(True))
'

head=$(git symbolic-ref HEAD)

git filter-repo --force \
  --blob-callback "$COMMON
if b'\0' not in blob.data[:8192]:
    blob.data = sub(blob.data)" \
  --message-callback "$COMMON
return sub(message)" \
  --refname-callback "$COMMON
return sub(refname)" \
  --filename-callback "$COMMON
return sub(filename)"

# point HEAD at the renamed default branch
git symbolic-ref HEAD "$(printf %s "$head" | sed 's/OCTAVI/NEXUS/g; s/Octavi/Nexus/g; s/octavi/nexus/gI')"

echo
echo "Done: $PWD"
echo "Leftovers on the default branch (credits or binaries):"
git grep -il octavi HEAD || echo "  none"
