#!/bin/sh
# Extra setup for the eod skill, run by the repo's install.sh after it links
# the skill into ~/.claude/skills/eod:
#   - links the scripts to ~/.claude/eod/ (log-issue.sh, record-run.sh, extract-window.py)
#   - builds ~/.claude/eod/eod-launcher, for running /eod on a launchd schedule
#   - moves aside an old /eod slash command, which would clash with the skill
#   - adds the EOD issue log rule to ~/.claude/CLAUDE.md, or updates an older copy
# Safe to re-run.
set -e

here=$(cd "$(dirname "$0")" && pwd)
claude="$HOME/.claude"

mkdir -p "$claude/eod"
for name in log-issue.sh record-run.sh extract-window.py; do
  src="$here/scripts/$name"
  dest="$claude/eod/$name"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    echo "ok      $dest"
  else
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      mv "$dest" "$dest.bak"
      echo "backup  $dest.bak"
    fi
    ln -s "$src" "$dest"
    echo "linked  $dest -> $src"
  fi
done

# Build the launcher only when its source changed. Each rebuild is a new
# binary to macOS, so a scheduled run asks for folder access once more.
launcher_src="$here/launcher/eod-launcher.c"
launcher="$claude/eod/eod-launcher"
if [ -x "$launcher" ] && cmp -s "$launcher_src" "$launcher.c"; then
  echo "ok      $launcher"
else
  # Build under the final name (it becomes the code signature's identifier),
  # then move it into place.
  build=$(mktemp -d)
  /usr/bin/clang -O2 -Wall -Wextra -o "$build/eod-launcher" "$launcher_src"
  mv "$build/eod-launcher" "$launcher"
  rmdir "$build"
  cp "$launcher_src" "$launcher.c"
  echo "built   $launcher"
fi

old="$claude/commands/eod.md"
if [ -L "$old" ]; then
  rm "$old"
  echo "removed $old (old slash command link; /eod is now a skill)"
elif [ -e "$old" ]; then
  mv "$old" "$old.bak"
  echo "backup  $old.bak (old slash command; /eod is now a skill)"
fi

# The rule is the "## EOD issue log" section, up to the next "## " heading.
# An older copy is replaced in place, so re-running setup updates it.
rule="$here/claude-md-rule.md"
md="$claude/CLAUDE.md"
# A CLAUDE.md that @-imports a file holding the rule already has it.
imported=""
if [ -f "$md" ]; then
  imported=$(sed -n 's/^@//p' "$md" | while IFS= read -r f; do
    case "$f" in ("~/"*) f="$HOME/${f#??}" ;; esac
    if grep -q '^## EOD issue log' "$f" 2>/dev/null; then echo "$f"; break; fi
  done)
fi
if [ -n "$imported" ] && ! grep -q '^## EOD issue log' "$md"; then
  echo "ok      $md imports the EOD issue log rule from $imported"
elif ! grep -q '^## EOD issue log' "$md" 2>/dev/null; then
  printf '\n' >> "$md"
  cat "$rule" >> "$md"
  echo "added   EOD issue log rule to $md"
else
  awk -v rule="$rule" '
    /^## EOD issue log/ { while ((getline line < rule) > 0) print line; skip = 1; next }
    skip && /^## / { skip = 0; print "" }
    !skip { print }
  ' "$md" > "$md.tmp"
  if cmp -s "$md" "$md.tmp"; then
    rm "$md.tmp"
    echo "ok      $md already has the current EOD issue log rule"
  else
    mv "$md.tmp" "$md"
    echo "updated EOD issue log rule in $md"
  fi
fi
