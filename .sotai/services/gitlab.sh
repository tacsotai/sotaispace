# GitLab.com and self-managed GitLab, through glab and jq. See README.md in this folder.
export GITLAB_HOST="$host"

service_tools() { echo glab jq; }
service_login() { glab auth status --hostname "$host" >/dev/null 2>&1 || { echo "Log in first: glab auth login --hostname $host" >&2; return 1; }; }
service_clone() { glab repo clone "$slug" "$1"; }
service_create() {
  local url
  url="$(glab api --hostname "$host" projects -X POST -f "name=$(basename "$1")" -f visibility=private | jq -er .http_url_to_repo)" || return 1
  git -C "$1" remote add origin "$url"
}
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
approved_at() {
  local times
  times="$(api "/issues/$1/resource_label_events?per_page=100" --paginate \
    | jq -r '.[] | select(.action == "add" and .label.name == "approve") | .created_at')" || return 1
  printf '%s\n' "$times" | tail -n 1
}
change_request() {
  local opened approved
  opened="$(api "/merge_requests?state=opened&source_branch=sotai/$1&per_page=100" \
    | jq -r '.[] | select((.draft | not) and .source_project_id == .target_project_id) | .created_at')" || return 1
  [ -n "$opened" ] || return 0
  approved="$(approved_at "$1")" || return 1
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
issue_comments() {
  api "/issues/$1/notes?per_page=100" --paginate \
    | jq -r --argjson t "$trusted" '.[] | select(.author.id | IN($t[])) | select((.system | not) and (.body // "") != "")
      | [.created_at, .author.username, "-", (.body | @base64)] | @tsv'
}
open_issues() {
  api "/issues?state=opened&per_page=100" --paginate \
    | jq -r --argjson t "$trusted" '.[] | select(.author.id | IN($t[])) | "#\(.iid) \(.title) [\(.labels | join(", "))]"'
}
open_pr() {
  api "/merge_requests?state=opened&source_branch=sotai/$1&per_page=100" \
    | jq -r 'map(select(.source_project_id == .target_project_id)) | .[0].iid // empty'
}
pr_text() {
  api "/merge_requests/$1" | jq -r 'select(.iid) | (if .state == "opened" then "open" else .state end) as $state
    | "# Merge request \(.iid) (\($state)\(if .draft then ", draft" else "" end), branch \(.source_branch)): \(.title)\n\n\(.description // "")"'
}

pr_state() { api "/merge_requests/$1" | jq -er 'if .state == "opened" then "open" else .state end'; }

comment_file() { api "/issues/$1/notes" -X POST -f "body=$(cat "$2")" >/dev/null; }
comment_pr() { api "/merge_requests/$1/notes" -X POST -f "body=$(cat "$2")" >/dev/null; }
create_issue() {
  api "/issues" -X POST -f "title=$1" ${3:+-f "labels=$3"} -f "description=$(cat "$2")" | jq -er .web_url
}
update_issue() { api "/issues/$1" -X PUT -f "description=$(cat "$2")" >/dev/null; }
create_pr() {
  api "/merge_requests" -X POST -f "source_branch=$1" -f "target_branch=$default_branch" \
    -f "title=$2" -f "description=$(cat "$3")" | jq -er .web_url
}
update_pr() { api "/merge_requests/$1" -X PUT -f "title=$2" -f "description=$(cat "$3")" >/dev/null; }
draft_pr() { glab mr update "$1" -R "$slug" --draft >/dev/null; }
ready_pr_again() { glab mr update "$1" -R "$slug" --ready >/dev/null; }
pr_checks() {
  local status
  while :; do
    status="$(api "/merge_requests/$1" | jq -er '.head_pipeline.status // "none"')" || return 1
    case "$status" in created|waiting_for_resource|preparing|pending|running) sleep 15 ;; *) break ;; esac
  done
  echo "Pipeline: $status"
  case "$status" in none|success|skipped|manual) ;; *) return 1 ;; esac
}
comment_issue() { api "/issues/$1/notes" -X POST -f "body=$2" >/dev/null; }
close_issue() { comment_issue "$1" "$2"; api "/issues/$1" -X PUT -f state_event=close >/dev/null; }
remove_approve() { api "/issues/$1" -X PUT -f remove_labels=approve >/dev/null; }
list_labels() { api "/labels?per_page=100" --paginate | jq -r '.[].name'; }
create_label() { api "/labels" -X POST -f "name=$1" -f "color=#$2" -f "description=$3" >/dev/null; }
