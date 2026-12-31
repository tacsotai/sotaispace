#!/usr/bin/env bash
# Check construction issues against facts a program can look up: the lines sotaispace
# reads, the issues they name, and whether every quoted source really says it.
#   check.sh draft <file>         an issue that is not created yet
#   check.sh sources <file>       only the sources, in a file that is no issue yet
#   check.sh inception <number>   the open construction issues of an inception issue,
#                                 except those the developer approved already
# Run it in the project's folder. It prints one line for each finding:
#   error:    has to be fixed
#   warning:  could not be confirmed; the developer is told
#   note:     compare it with what you meant
# Exit code: 0 no errors, 1 errors, 2 the check itself could not run.
set -uo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
dir="${SOTAI_DIR:-$PWD}"
usage() { echo "usage: $0 draft <file> | sources <file> | inception <number>" >&2; exit 2; }
[ $# -eq 2 ] || usage
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
find_remote "$dir" || { echo "Not a project on a known Git service: $dir" >&2; exit 2; }
use_service && service_open || { echo "Cannot read $host/$slug" >&2; exit 2; }
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
failed=0
finding() { [ "$1" = error ] && failed=1; echo "$1: $label$2"; }

# title_of <number>: the title of an issue, read once. Fails when there is none.
title_of() {
  [ -f "$tmp/title-$1" ] || issue_title "$1" > "$tmp/title-$1" 2>/dev/null || : > "$tmp/title-$1"
  [ -s "$tmp/title-$1" ] && cat "$tmp/title-$1"
}

# issue_words <number>: the text of an issue and of its comments, where the developer
# may have decided something
issue_words() {
  local rows when who place text
  issue_body "$1" && rows="$(issue_comments "$1")" || return 1
  while IFS='	' read -r when who place text; do
    [ -z "$text" ] || comment_text "$when" "$who" "$place" "$text"
  done <<< "$rows"
}

# says <text file> <quote>: is the quote in the text? Only letters and digits count,
# so line breaks, HTML tags, and Markdown signs make no difference.
says() {
  QUOTE="$2" perl -MEncode=decode -0777 -ne '
    my $text = decode("UTF-8", $_); my $quote = decode("UTF-8", $ENV{QUOTE});
    my $plain = sub { my $s = lc shift; $s =~ s/[^\p{L}\p{N}]+//g; $s };
    my $want = $plain->($quote);
    (my $links = $text) =~ s/\]\([^)\s]*\)/]/g;
    (my $html = $text) =~ s/<(script|style)\b.*?<\/\1>//gsi;
    $html =~ s/<[^>]*>//g;
    my %named = (amp => "&", lt => "<", gt => ">", quot => "\"", apos => "\x27", nbsp => " ");
    $html =~ s/&#x([0-9a-f]+);/chr hex $1/gie; $html =~ s/&#(\d+);/chr $1/ge;
    $html =~ s/&(\w+);/$named{$1} \/\/ " "/ge;
    for ($text, $links, $html) { exit 0 if index($plain->($_), $want) >= 0 }
    exit 1' "$1"
}
long_enough() { QUOTE="$1" perl -MEncode=decode -e '$_ = decode("UTF-8", $ENV{QUOTE}); s/[^\p{L}\p{N}]+//g; exit(length($_) >= 8 ? 0 : 1)'; }

# check_source <line>: - <file, project:file, #issue, or URL>: "<quote>"
check_source() {
  local line="$1" ref quote text="$tmp/text" code rc repo path
  if [[ ! "$line" =~ ^-\ (.+):\ \"(.+)\"[[:space:]]*$ ]]; then
    finding error "write a source as - <file or URL>: \"<exact words from it>\", not: $line"; return
  fi
  ref="${BASH_REMATCH[1]}"; quote="${BASH_REMATCH[2]}"
  long_enough "$quote" || { finding error "the quote from $ref is too short to prove anything: \"$quote\""; return; }
  case "$ref" in
    https://*)
      code="$(curl -sL --compressed --max-time 30 --max-filesize 10000000 --proto '=https' --proto-redir '=https' \
        -A 'Mozilla/5.0 (compatible; sotaispace)' -o "$text" -w '%{http_code}' -- "$ref")"; rc=$?
      case "$rc:$code" in
        0:200) ;;
        6:*|0:404|0:410) finding error "this page does not exist: $ref"; return ;;
        *) finding warning "could not read $ref (HTTP $code), so its quote is not confirmed"; return ;;
      esac
      ;;
    http://*) finding error "use an https address: $ref"; return ;;
    \#[0-9]*)
      if [[ ! "$ref" =~ ^#[0-9]+$ ]] || ! issue_words "${ref#\#}" > "$text" 2>/dev/null; then
        finding error "there is no issue $ref"; return
      fi
      ;;
    *)
      repo="$dir"; path="$ref"
      if [[ "$ref" =~ ^([A-Za-z0-9._-]+):(.+)$ ]] && [ -e "$WORKSPACE/${BASH_REMATCH[1]}/.git" ]; then
        repo="$WORKSPACE/${BASH_REMATCH[1]}"; path="${BASH_REMATCH[2]}"
      fi
      git -C "$repo" show "$(default_ref "$repo"):$path" > "$text" 2>/dev/null \
        || { finding error "this file is not on the default branch: $ref (write only its path)"; return; }
      ;;
  esac
  says "$text" "$quote" \
    || finding error "$ref does not say: \"$quote\". Open it again. Quote its exact words, correct the claim, or move the claim to Assumptions"
}

# check_sources <file>: every line below Sources:
check_sources() {
  local line
  if [ "$(grep -c '^Sources:$' "$1")" != 1 ]; then
    finding error "it needs one line that says exactly Sources: and below it the sources, one for each line"
  else
    sed '1,/^Sources:$/d' "$1" | awk '/^[[:space:]]*$/ { if (seen) exit; next } { seen = 1; print }' > "$tmp/sources"
    [ -s "$tmp/sources" ] || finding error "there is nothing below Sources:"
    while IFS= read -r line; do check_source "$line"; done < "$tmp/sources"
  fi
}

# default_ref <repository>: its default branch, as fetched last
default_ref() {
  if [ "$1" = "$dir" ]; then echo "origin/$default_branch"
  else git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD || echo origin/HEAD; fi
}

# names <file>: words that look like the name of a product or a technology, outside
# code and the sources: KV, DynamoDB, or a capital letter in the middle of a sentence
names() {
  perl -MEncode=decode,encode -0777 -ne '
    $_ = decode("UTF-8", $_);
    s/^Sources:.*?(?=^\s*$|\z)//msg; s/```.*?```//gs; s/`[^`]*`//g; s{https?://\S+}{}g; s/[*_]{2}//g;
    my %common = map { $_ => 1 } qw(API APIs HTTP HTTPS URL URLs JSON YAML HTML CSS CLI SDK ID IDs UI UX OK CI CD PR PRs
      README AGENTS TODO UTF SQL REST CRUD AI LLM TTL DNS TLS SSL CPU RAM OS I GET POST PUT DELETE PATCH);
    my %seen;
    while (/(?<![A-Za-z0-9_.\/-])([A-Z][A-Za-z0-9]*[A-Z][A-Za-z0-9]*|(?<=[a-z,] )[A-Z][a-z][A-Za-z0-9]+)(?![A-Za-z0-9_])/g) {
      print encode("UTF-8", "$1\n") unless $common{$1} || $seen{$1}++;
    }' "$1"
}

# check_body <file> <number or empty> <inception number or empty>
check_body() {
  local body="$1" self="$2" parent="$3" first line deps n title unknown="" name
  tr -d '\r' < "$body" > "$tmp/body"; body="$tmp/body"
  first="$(grep -m 1 '[^[:space:]]' "$body")"
  if [[ "$first" =~ ^Inception:\ #([0-9]+)$ ]]; then
    [ -n "$parent" ] || parent="${BASH_REMATCH[1]}"
    title_of "${BASH_REMATCH[1]}" >/dev/null || finding error "there is no issue #${BASH_REMATCH[1]}"
  else
    finding error "the first line must be exactly: Inception: #<number>"
  fi

  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if [[ ! "$line" =~ ^Depends\ on:\ #[0-9]+(,\ #[0-9]+)*$ ]]; then
      finding error "write dependencies on a line of their own, without bold or comments, exactly like: Depends on: #3, #4. Not: $line"
    fi
    deps="$(printf '%s' "$line" | grep -oE '#[0-9]+' | tr -d '#')"
    for n in $deps; do
      if [ "$n" = "$self" ]; then finding error "it depends on itself"
      elif [ "$n" = "$parent" ]; then finding error "it depends on its inception issue #$n, which closes last"
      elif title="$(title_of "$n")"; then
        finding note "depends on #$n, which is \"$title\""
        [ -z "$self" ] || echo "$self $n" >> "$tmp/edges"
      else finding error "there is no issue #$n to depend on"; fi
    done
  done <<< "$(grep -iE '^[^[:alnum:]]*Depends on[^[:alnum:]]*:' "$body")"

  # Every other issue it mentions
  for n in $(grep -viE '^[^[:alnum:]]*(Depends on|Inception)[^[:alnum:]]*:' "$body" | perl -ne 'print "$1\n" while /(?<![\w&\/#])#([1-9]\d{0,5})(?!\w)/g' | sort -un); do
    if title="$(title_of "$n")"; then finding note "mentions #$n, which is \"$title\""
    else finding error "there is no issue #$n"; fi
  done

  check_sources "$body"

  # A name that neither the project nor the request mentions is the writer's own
  # idea. It may be a good one, so it is no error, but the developer has to see it.
  : > "$tmp/request"
  [ -z "$parent" ] || { title_of "$parent"; issue_words "$parent" 2>/dev/null; } > "$tmp/request"
  for name in $(names "$body"); do
    grep -qiE "(^|[^A-Za-z0-9])$name([^A-Za-z0-9]|\$)" "$tmp/request" && continue
    git -C "$dir" grep -qiE "(^|[^A-Za-z0-9])$name([^A-Za-z0-9]|\$)" "origin/$default_branch" -- 2>/dev/null && continue
    unknown="$unknown${unknown:+, }$name"
  done
  [ -z "$unknown" ] || finding warning "the project does not name: $unknown"
}

: > "$tmp/edges"
case "$1" in
  draft)
    [ -s "$2" ] || { echo "No such draft: $2" >&2; exit 2; }
    label=""; check_body "$2" "" ""
    ;;
  sources)
    [ -s "$2" ] || { echo "No such file: $2" >&2; exit 2; }
    label=""; tr -d '\r' < "$2" > "$tmp/body"; check_sources "$tmp/body"
    ;;
  inception)
    [[ "$2" =~ ^[0-9]+$ ]] || usage
    issues="$(linked_issues "$2")" || { echo "Cannot read the issues of $host/$slug" >&2; exit 2; }
    approved="$(approved_issues construction)" || { echo "Cannot read the issues of $host/$slug" >&2; exit 2; }
    label=""
    [ -n "$issues" ] || [ -n "$(linked_states "$2")" ] || finding error "no construction issue has the line Inception: #$2"
    for number in $issues; do
      printf '%s\n' "$approved" | grep -qx "$number" && continue
      issue_body "$number" > "$tmp/issue" || { echo "Cannot read #$number" >&2; exit 2; }
      label="#$number "; check_body "$tmp/issue" "$number" "$2"
    done
    # Issues that wait for each other never start. tsort is in POSIX.
    label=""
    tsort < "$tmp/edges" >/dev/null 2>"$tmp/circle"
    [ ! -s "$tmp/circle" ] || finding error "these issues depend on each other in a circle: $(grep -oE '[0-9]+$' "$tmp/circle" | sed 's/^/#/' | tr '\n' ' ')"
    ;;
  *) usage ;;
esac
[ "$failed" = 0 ] && echo "The check found no errors."
exit "$failed"
