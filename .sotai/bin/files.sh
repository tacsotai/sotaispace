# Tell files that tools create, and files that may hold secrets, from the work itself.
# Sourced by services.sh and the git hooks. Nothing here deletes a file. Works with bash 3.2.

LOCK_FILES='(^|/)(package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|uv\.lock|poetry\.lock|Pipfile\.lock|gradle\.lockfile|packages\.lock\.json|go\.sum|Cargo\.lock|Gemfile\.lock|composer\.lock|Package\.resolved|pubspec\.lock|\.terraform\.lock\.hcl)$'

secret_names() { printf '%s\n' .env '.env.*' '!.env.example' '!.env.sample' '!.env.template' '!.env.dist' '*.tfstate' '*.tfstate.*'; }

# files_of <folder>: every file in Git, and every new one that is not ignored
files_of() { git -c core.quotePath=false -C "$1" ls-files -c -o --exclude-standard; }

# on_branches <folder> <git command ...>: its output for each branch of sotaispace. In a
# new project, the default branch shows neither the language nor what to ignore yet.
on_branches() {
  local folder="$1" branch; shift
  git -C "$folder" for-each-ref --format='%(refname)' refs/heads/sotai | while IFS= read -r branch; do
    git -c core.quotePath=false -C "$folder" "${@/BRANCH/$branch}" 2>/dev/null; echo
  done
}

# generated_names <folder> [all]: the lines of generated.txt for the languages that the
# project uses. With all, also the ones that depend on the project
generated_names() {
  { files_of "$1"; on_branches "$1" ls-tree -r --name-only BRANCH; } | sed 's|.*/||' | sort -u | awk -v all="${2:-}" '
    NR == FNR {
      if (/^#/ || !NF) next
      if (/^\[/) { s++; sub(/^\[[^]]*\] */, ""); marks[s] = $0; next }
      if (/^\? /) { if (all == "") next; sub(/^\? /, "") }
      names[s] = names[s] $0 "\n"; next
    }
    { have[$0] = 1; n = split($0, part, "."); if (n > 1) have["*." part[n]] = 1 }
    END { for (i = 1; i <= s; i++) { n = split(marks[i], m, " ")
      for (j = 1; j <= n; j++) if (m[j] in have) { printf "%s", names[i]; break } } }
  ' "$SOTAI/generated.txt" - | awk '!seen[$0]++'
}

# tool_folders <folder>: build folders with a common name, such as target/, but only
# with a sign in them that a tool made them, and nothing in them that is in Git
tool_folders() {
  { git -c core.quotePath=false -C "$1" ls-tree -r --name-only HEAD 2>/dev/null; echo; files_of "$1"; } | awk '
    function beside(folder, names,   up, n, i, name) {
      up = folder; sub(/[^\/]*$/, "", up); n = split(names, name, " ")
      for (i = 1; i <= n; i++) if ((up name[i]) in file) return 1
      return 0
    }
    /^$/ { new = 1; next }
    !new { p = $0; while (sub(/\/[^\/]*$/, "", p)) { if (p in kept) break; kept[p] = 1 }; next }
    { file[$0] = 1; p = $0 }
    /\/(CACHEDIR\.TAG|CMakeCache\.txt)$/ { sub(/\/[^\/]*$/, "", p); found[p] = ""; next }
    /(^|\/)vendor\/composer\/installed\.json$/ { sub(/\/composer\/installed\.json$/, "", p); found[p] = "composer.json"; next }
    match($0, /(^|\/)target\/(classes|maven-status|surefire-reports)\//) { p = substr($0, 1, RSTART + RLENGTH - 2); sub(/\/[^\/]*$/, "", p); found[p] = "pom.xml"; next }
    match($0, /(^|\/)build\/(classes|libs|reports|test-results|tmp|kotlin)\//) { p = substr($0, 1, RSTART + RLENGTH - 2); sub(/\/[^\/]*$/, "", p); found[p] = "build.gradle build.gradle.kts"; next }
    END { for (p in found) if (!(p in kept) && (found[p] == "" || beside(p, found[p]))) { gsub(/[][*?\\]/, "\\\\&", p); print "/" p "/" } }'
}

# ignored_names <folder> [secrets]: what does not count as work, as lines of .gitignore.
# The user's own global file comes first, because this replaces it. GENERATED_FILES is in
# config.env.
ignored_names() {
  local own name
  own="$(git -C "$1" config --path core.excludesFile)" || own="${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"
  [ ! -f "$own" ] || { cat "$own"; echo; }
  on_branches "$1" show BRANCH:.gitignore
  generated_names "$1"; tool_folders "$1"
  # shellcheck disable=SC2086
  (set -f; for name in ${GENERATED_FILES:-}; do printf '%s\n' "$name"; done)
  [ -z "${2:-}" ] || secret_names
}

# git_without <folder> <file with names> <git arguments ...>: git, as if these names were
# in .gitignore. What the project's own .gitignore says goes first.
git_without() { git -c core.quotePath=false -c core.excludesFile="$2" -C "$1" "${@:3}"; }

# matching <folder> <file with names>: the paths on standard input that one of the names
# covers, unless the project's own .gitignore decides about them
matching() {
  grep . | git_without "$1" "$2" check-ignore -v --no-index --stdin \
    | awk -F '\t' -v from="$2:" 'index($1, from) == 1 { rest = substr($1, length(from) + 1); sub(/^[0-9]*:/, "", rest)
        if (rest !~ /^!/) print substr($0, length($1) + 2) }'
}

# without <lines>: standard input, without these lines and empty ones
without() { DROP="$1" awk 'BEGIN { n = split(ENVIRON["DROP"], d, "\n"); for (i = 1; i <= n; i++) no[d[i]] = 1 } NF && !($0 in no)'; }

# list_files <heading> <paths>: at most ten of them
list_files() {
  [ -n "$2" ] || return 0
  printf '%s\n' "$1"
  printf '%s\n' "$2" | awk 'NR <= 10 { print "- " $0 } END { if (NR > 10) print "- and " NR - 10 " more" }'
}

# uncommitted <folder>: name what is not committed, and what to do with it. Prints
# nothing when only files that tools create are left.
uncommitted() {
  local tmp changed locks new secrets made
  tmp="$(mktemp -d)" || return 1
  ignored_names "$1" > "$tmp/ignored"; secret_names > "$tmp/secret"; generated_names "$1" all > "$tmp/all"
  changed="$(git -c core.quotePath=false -C "$1" diff --name-only HEAD)"
  locks="$(printf '%s\n' "$changed" | grep -E "$LOCK_FILES")"
  changed="$(printf '%s\n' "$changed" | without "$locks")"
  new="$(git_without "$1" "$tmp/ignored" ls-files -o --exclude-standard)"
  secrets="$(printf '%s\n' "$new" | matching "$1" "$tmp/secret")"
  new="$(printf '%s\n' "$new" | without "$secrets")"
  made="$(printf '%s\n' "$new" | matching "$1" "$tmp/all")"
  new="$(printf '%s\n' "$new" | without "$made")"
  rm -rf "$tmp"
  list_files "Changed files that are not committed. Commit them if they belong to the work. If not, undo the change: git restore --staged --worktree <file>" "$changed"
  list_files "Changed lock files. Commit them together with the change of the dependencies. If the issue changes none, undo the change: git restore --staged --worktree <file>" "$locks"
  list_files "New files that are not committed. Commit the ones that belong to the work, by name. Remove one only if you made it and nobody needs it:" "$new"
  list_files "New files that look as if a tool made them. If so, do not commit and do not remove them. Run: $SOTAI/bin/hub.sh gitignore, and commit .gitignore. If you wrote them yourself, commit them:" "$made"
  list_files "Files that may hold secrets. Do not commit, remove, or print them. Add their names to .gitignore, and commit that:" "$secrets"
}

# add_ignored <folder>: add what is missing for the project's languages to .gitignore.
# Existing lines stay as they are, and nothing is added that covers a file in Git.
add_ignored() {
  local file="$1/.gitignore" tmp name bare added=""
  tmp="$(mktemp)" || return 1
  while IFS= read -r name; do
    bare="${name#/}"; bare="${bare%/}"
    [ ! -f "$file" ] || ! tr -d '\r' < "$file" | sed 's|^/||; s|/$||' | grep -qxF -- "$bare" || continue
    printf '%s\n' "$name" > "$tmp"
    case "$name" in '!'*) ;; *) [ -z "$(git -C "$1" ls-files -c -i --exclude-from="$tmp")" ] || continue ;; esac
    added="$added$name
"
  done <<< "$(generated_names "$1" all; secret_names)"
  rm -f "$tmp"
  [ -n "$added" ] || { echo ".gitignore has everything already."; return 0; }
  { if [ -s "$file" ]; then [ -z "$(tail -c 1 "$file")" ] || echo; echo; fi
    echo "# Created by tools, or secret"; printf '%s' "$added"; } >> "$file" || return 1
  printf 'Added to .gitignore:\n%s' "$added"
}
