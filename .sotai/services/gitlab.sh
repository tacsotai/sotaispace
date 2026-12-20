# GitLab.com and self-managed GitLab, through glab and jq. See README.md in this folder.
export GITLAB_HOST="$host"

service_tools() { echo glab jq; }
service_login() { glab auth status --hostname "$host" >/dev/null 2>&1 || { echo "Log in first: glab auth login --hostname $host" >&2; return 1; }; }
service_clone() { glab repo clone "$slug" "$1"; }
# api <path below the project> [option ...]
api() {
  local path="$1"; shift
  glab api --hostname "$host" "$@" "projects/$(printf '%s' "$slug" | jq -sRr @uri)$path"
}
service_open() {
  local out
  out="$(api "" 2>/dev/null | jq -r '[.path_with_namespace, .web_url, .default_branch] | join(" ")')" || return 1
  read -r slug web default_branch <<< "$out"
  # Only members who can push (Developer and above) can hand work to the agent.
  trusted="$(api "/members/all?per_page=100" --paginate | jq -cs 'add | map(select(.access_level >= 30) | .id)')"
}
issue_url() { echo "$web/-/issues/$1"; }

approved_issues() {
  api "/issues?state=opened&labels=approve,$1&per_page=100" --paginate \
    | jq -r --argjson t "$trusted" '.[] | select(.author.id | IN($t[])) | .iid'
}
linked_states() {
  api "/issues?labels=construction&per_page=100" --paginate \
    | jq -r --argjson t "$trusted" --arg n "$1" '.[] | select(.author.id | IN($t[]))
      | select((.description // "") | test("(^|\\n)Inception: #" + $n + "([^0-9]|$)"))
      | if .state == "opened" then "open" else .state end'
}
linked_issues() {
  api "/issues?state=opened&labels=construction&per_page=100" --paginate \
    | jq -r --argjson t "$trusted" --arg n "$1" '.[] | select(.author.id | IN($t[]))
      | select((.description // "") | test("(^|\\n)Inception: #" + $n + "([^0-9]|$)")) | .iid'
}
issue_title() { api "/issues/$1" | jq -r '.title // empty'; }
issue_body() { api "/issues/$1" | jq -r '.description // ""'; }
issue_state() { api "/issues/$1" | jq -r 'if .state == "opened" then "open" else .state end'; }
comments_with() {
  api "/issues/$1/notes?per_page=100" --paginate \
    | jq -r --argjson t "$trusted" --arg text "$2" '.[] | select(.author.id | IN($t[])) | select(.body | contains($text)) | .id'
}
ready_pr() {
  api "/merge_requests?state=opened&source_branch=sotai/$1&per_page=100" \
    | jq -r '.[] | select((.draft | not) and .source_project_id == .target_project_id) | .web_url'
}
change_request() {
  local opened approved
  opened="$(api "/merge_requests?state=opened&source_branch=sotai/$1&per_page=100" \
    | jq -r '.[] | select((.draft | not) and .source_project_id == .target_project_id) | .created_at')" || return 1
  [ -n "$opened" ] || return 0
  approved="$(api "/issues/$1/resource_label_events?per_page=100" --paginate \
    | jq -r '.[] | select(.action == "add" and .label.name == "approve") | .created_at')" || return 1
  newer_approval "$opened" "$approved"
}
pr_comments_with() {
  api "/merge_requests/$1/notes?per_page=100" --paginate \
    | jq -r --argjson t "$trusted" --arg text "$2" '.[] | select(.author.id | IN($t[])) | select(.body | contains($text)) | .id'
}
pr_comments() {
  api "/merge_requests/$1/notes?per_page=100" --paginate \
    | jq -r --argjson t "$trusted" '.[] | select(.author.id | IN($t[])) | select((.system | not) and (.body // "") != "")
      | [.created_at, .author.username,
         (if .position then "\(.position.new_path // .position.old_path):\(.position.new_line // .position.old_line // "file")" else "-" end),
         (.body | @base64)] | @tsv'
}

comment_issue() { api "/issues/$1/notes" -X POST -f "body=$2" >/dev/null; }
close_issue() { comment_issue "$1" "$2"; api "/issues/$1" -X PUT -f state_event=close >/dev/null; }
remove_approve() { api "/issues/$1" -X PUT -f remove_labels=approve >/dev/null; }
list_labels() { api "/labels?per_page=100" --paginate | jq -r '.[].name'; }
create_label() { api "/labels" -X POST -f "name=$1" -f "color=#$2" -f "description=$3" >/dev/null; }
