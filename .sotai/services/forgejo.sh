# Forgejo, through its HTTP API with curl and jq. See README.md in this folder.
case "$PLAIN_HTTP" in *" $host "*) server="http://$host" ;; *) server="https://$host" ;; esac
token_file="${XDG_CONFIG_HOME:-$HOME/.config}/sotaispace/$(printf '%s' "$host" | tr : _).token"
# A title that starts like this makes a pull request a draft. There is no field for it.
DRAFT='^\\s*(\\[wip\\]|wip:)\\s*'

service_tools() { echo curl jq; }
service_login() {
  local code
  if [ ! -s "$token_file" ]; then
    cat >&2 <<END
Log in first. Create an access token on $server/user/settings/applications that can read
and write repositories and issues. Then run this, paste the token, and press Return and Control-D:
  mkdir -p "$(dirname "$token_file")" && (umask 077; cat > "$token_file")
END
    return 1
  fi
  case "$(ls -lL "$token_file" | cut -c 5-10)" in
    ------) ;;
    *) echo "Others can read your token. Run: chmod 600 \"$token_file\"" >&2; return 1 ;;
  esac
  # A token that may not read its user gets another answer than a wrong one. Both make
  # curl fail, and add.sh stops at the first command that fails.
  code="$(call "$server/api/v1/user" -o /dev/null -w '%{http_code}' 2>/dev/null)" || true
  case "$code" in
    401) echo "$host does not accept the token in $token_file. Create a new one." >&2; return 1 ;;
    000|'') echo "Cannot reach $server" >&2; return 1 ;;
  esac
}
# Git asks for the token when it needs it, so it is not written into the clone.
helper="!f() { [ \"\$1\" = get ] && echo username=token && echo \"password=\$(cat '$token_file')\"; }; f"
service_clone() {
  git clone -c "credential.$server.helper=" -c "credential.$server.helper=$helper" "$server/$slug.git" "$1"
}
# service_join <folder>: a clone that the developer put there gets the token too, unless
# it has a way to log in of its own, or uses SSH.
service_join() {
  case "$(git -C "$1" config --get remote.origin.url)" in "$server"/*) ;; *) return 0 ;; esac
  [ -z "$(git -C "$1" config --local --get-all "credential.$server.helper")" ] || return 0
  git -C "$1" config --add "credential.$server.helper" "" && git -C "$1" config --add "credential.$server.helper" "$helper"
}

# The repository belongs to the user of the token.
service_create() {
  local made
  made="$(jq -n --arg n "$(basename "$1")" '{name: $n, private: true, default_branch: "main"}' \
    | call "$server/api/v1/user/repos" -X POST -H 'Content-Type: application/json' --data-binary @- | jq -er .full_name)" \
    || { echo "The token may not create repositories. Create it yourself on $server/repo/create, and push." >&2; return 1; }
  git -C "$1" remote add origin "$server/$made.git" && service_join "$1"
}

# call <url> [curl option ...]: curl gets the token from a file, so that the list of
# processes does not show it.
call() {
  local url="$1"; shift
  curl -fsS --max-time 60 -K <(printf 'header = "Authorization: token %s"\n' "$(cat "$token_file")") "$@" "$url"
}
# api <path below the project> [curl option ...]
api() {
  local path="$1"; shift
  call "$server/api/v1/repos/$slug$path" "$@"
}
# pages <url>: every page of a list, as one array for each. Not for a list that the
# server gives in one piece, such as comments.
pages() {
  local page=1 out mark='?'
  case "$1" in *\?*) mark='&' ;; esac
  while :; do
    out="$(call "$1${mark}limit=50&page=$page")" || return 1
    [ "$(printf '%s' "$out" | jq length)" -gt 0 ] || return 0
    printf '%s\n' "$out"
    page=$((page + 1))
  done
}
# api_send <method> <path>: with the JSON from the standard input
api_send() { api "$2" -X "$1" -H 'Content-Type: application/json' --data-binary @-; }

service_open() {
  local out
  out="$(api "" 2>/dev/null | jq -er '[.full_name, .html_url, .default_branch] | join(" ")')" || return 1
  read -r slug web default_branch <<< "$out"
  trusted="$(who_can_push)"
}
# who_can_push: the IDs of the users who can hand work to the agent. In the project of
# a user, those whom an issue can be assigned to are those who can push. In an
# organization, that list also has people who can only read. What each one may do, Forgejo
# tells only an administrator of the project.
who_can_push() {
  local people code id name all=""
  people="$(api /assignees | jq -r '.[] | "\(.id) \(.login)"')" || return 1
  code="$(api /teams -o /dev/null -w '%{http_code}' 2>/dev/null)"
  case "$code" in
    405) all=yes ;;   # not in an organization
    200) ;;
    *) return 1 ;;
  esac
  while read -r id name; do
    [ -n "$name" ] || continue
    if [ -z "$all" ]; then
      code="$(api "/collaborators/$name/permission" 2>/dev/null | jq -er .permission)" \
        || { echo "In an organization, the token must be from an administrator of $slug" >&2; return 1; }
      case "$code" in write|admin|owner) ;; *) continue ;; esac
    fi
    echo "$id"
  done <<< "$people" | jq -cs .
}
issue_url() { echo "$web/issues/$1"; }

# issues <state>: every trusted issue, one on each line. Forgejo ignores a label in the
# query when the project does not have it, and then lists everything. So has_label() looks.
issues() {
  pages "$server/api/v1/repos/$slug/issues?type=issues&state=$1" \
    | jq -c --argjson t "$trusted" '.[] | select(.user.id | IN($t[]))'
}
HAS='def has_label($l): any(.labels[]?; .name == $l);'
LINKED='select(has_label("construction")) | select((.body // "") | test("(^|\\n)Inception: #" + $n + "([^0-9]|$)"))'
approved_issues() { issues open | jq -r --arg l "$1" "$HAS"' select(has_label("approve") and has_label($l)) | .number'; }
linked_states() { issues all | jq -r --arg n "$1" "$HAS $LINKED | .state"; }
linked_issues() { issues open | jq -r --arg n "$1" "$HAS $LINKED | .number"; }
issue_title() { api "/issues/$1" | jq -r '.title // empty'; }
issue_body() { api "/issues/$1" | jq -r '.body // ""'; }
issue_state() { api "/issues/$1" | jq -er .state; }
comments_with() {
  api "/issues/$1/comments" \
    | jq -r --argjson t "$trusted" --arg text "$2" '.[] | select(.user.id | IN($t[])) | select(.body | contains($text)) | .id'
}

# Times have the time zone of the server. The others compare them as text.
UTC='def utc: capture("^(?<t>[^.Z+]+?)([.][0-9]+)?(Z|(?<sign>[+-])(?<h>[0-9]+):(?<m>[0-9]+))$")
  | (((.h // "0" | tonumber) * 60 + (.m // "0" | tonumber)) * 60 * (if .sign == "-" then -1 else 1 end)) as $ahead
  | (.t + "Z" | fromdateiso8601) - $ahead | todateiso8601;'
# pulls <number>: the open pull requests from sotai/<number>, one on each line, without forks
pulls() {
  pages "$server/api/v1/repos/$slug/pulls?state=open" \
    | jq -c --arg b "sotai/$1" '.[] | select(.head.ref == $b and .head.repo_id == .base.repo_id)'
}
ready_pr() { pulls "$1" | jq -r 'select(.draft | not) | .html_url'; }
approved_at() {
  local times
  times="$(pages "$server/api/v1/repos/$slug/issues/$1/timeline" \
    | jq -r "$UTC"' .[] | select(.type == "label" and .body == "1" and .label.name == "approve") | .created_at | utc')" || return 1
  printf '%s\n' "$times" | tail -n 1
}
change_request() {
  local opened approved
  opened="$(pulls "$1" | jq -r "$UTC"' select(.draft | not) | .created_at | utc')" || return 1
  [ -n "$opened" ] || return 0
  approved="$(approved_at "$1")" || return 1
  newer_approval "$opened" "$approved"
}
# The comments on a pull request are those of the issue with its number.
pr_comments_with() { comments_with "$1" "$2"; }
ROW='select(.user.id | IN($t[])) | select((.body // "") != "")'
issue_comments() {
  api "/issues/$1/comments" \
    | jq -r --argjson t "$trusted" "$UTC .[] | $ROW"' | [(.created_at | utc), .user.login, "-", (.body | @base64)] | @tsv'
}
# Each review has its own list of comments on lines.
pr_comments() {
  local reviews id
  issue_comments "$1" || return 1
  reviews="$(pages "$server/api/v1/repos/$slug/pulls/$1/reviews" | jq -c '.[] | select(.state != "PENDING")')" || return 1
  printf '%s\n' "$reviews" \
    | jq -r --argjson t "$trusted" "$UTC $ROW"' | [(.submitted_at | utc), .user.login, "-", (.body | @base64)] | @tsv' || return 1
  for id in $(printf '%s\n' "$reviews" | jq -r 'select(.comments_count != 0) | .id'); do
    api "/pulls/$1/reviews/$id/comments" \
      | jq -r --argjson t "$trusted" "$UTC .[] | $ROW"' | [(.created_at | utc), .user.login,
          "\(.path):\([.position, .original_position] | map(select(. != null and . > 0)) | .[0] // "file")", (.body | @base64)] | @tsv' || return 1
  done
}
open_issues() { issues open | jq -r '"#\(.number) \(.title) [\(.labels | map(.name) | join(", "))]"'; }
open_pr() { pulls "$1" | jq -rs '.[0].number // empty'; }
pr_text() {
  api "/pulls/$1" | jq -r '"# Pull request \(.number) (\(if .merged then "merged" else .state end)\(if .draft then ", draft" else "" end), branch \(.head.ref)): \(.title | sub("'"$DRAFT"'"; ""; "i"))\n\n\(.body // "")"'
}
pr_state() { api "/pulls/$1" | jq -er 'if .merged then "merged" else .state end'; }

comment_file() { jq -n --rawfile b "$2" '{body: $b}' | api_send POST "/issues/$1/comments" >/dev/null; }
comment_pr() { comment_file "$1" "$2"; }
create_issue() {
  local label='[]'
  if [ -n "${3:-}" ]; then
    label="$(pages "$server/api/v1/repos/$slug/labels" | jq -cs --arg l "$3" 'add // [] | map(select(.name == $l) | .id)')" || return 1
    [ "$label" != '[]' ] || { echo "$slug has no label $3" >&2; return 1; }
  fi
  jq -n --arg t "$1" --rawfile b "$2" --argjson l "$label" '{title: $t, body: $b, labels: $l}' | api_send POST /issues | jq -er .html_url
}
update_issue() { jq -n --rawfile b "$2" '{body: $b}' | api_send PATCH "/issues/$1" >/dev/null; }
create_pr() {
  jq -n --arg h "$1" --arg d "$default_branch" --arg t "$2" --rawfile b "$3" '{head: $h, base: $d, title: $t, body: $b}' \
    | api_send POST /pulls | jq -er .html_url
}
# A new title must not make a draft ready.
update_pr() {
  local draft
  draft="$(api "/pulls/$1" | jq -r .draft)" || return 1
  jq -n --arg t "$2" --rawfile b "$3" --argjson d "$draft" \
    '{title: (if $d and ($t | test("'"$DRAFT"'"; "i") | not) then "WIP: " + $t else $t end), body: $b}' \
    | api_send PATCH "/pulls/$1" >/dev/null
}
retitle() { api "/pulls/$1" | jq "{title: (.title | $2)}" | api_send PATCH "/pulls/$1" >/dev/null; }
draft_pr() { retitle "$1" 'if test("'"$DRAFT"'"; "i") then . else "WIP: " + . end'; }
ready_pr_again() { retitle "$1" 'sub("'"$DRAFT"'"; ""; "i")'; }
pr_checks() {
  local sha out state
  sha="$(api "/pulls/$1" | jq -er .head.sha)" || return 1
  while :; do
    out="$(api "/commits/$sha/status")" || return 1
    state="$(printf '%s' "$out" | jq -r 'if .total_count == 0 then "none" else .state end')" || return 1
    [ "$state" = pending ] || break
    sleep 15
  done
  printf '%s' "$out" | jq -r '.statuses[]? | "\(.context): \(.status)"'
  echo "Checks: $state"
  case "$state" in none|success|warning|skipped) ;; *) return 1 ;; esac
}
comment_issue() { jq -n --arg b "$2" '{body: $b}' | api_send POST "/issues/$1/comments" >/dev/null; }
close_issue() { comment_issue "$1" "$2" && echo '{"state": "closed"}' | api_send PATCH "/issues/$1" >/dev/null; }
remove_approve() { api "/issues/$1/labels/approve" -X DELETE >/dev/null; }
list_labels() { pages "$server/api/v1/repos/$slug/labels" | jq -r '.[].name'; }
create_label() {
  jq -n --arg n "$1" --arg c "#$2" --arg d "$3" '{name: $n, color: $c, description: $d}' | api_send POST /labels >/dev/null
}
