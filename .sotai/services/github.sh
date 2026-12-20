# GitHub and GitHub Enterprise, through gh. See README.md in this folder.
export GH_HOST="$host"
# Only people with a role in the repository can hand work to the agent.
TRUSTED='select(.author_association == "OWNER" or .author_association == "MEMBER" or .author_association == "COLLABORATOR")'

service_tools() { echo gh; }
service_login() { gh auth status --hostname "$host" >/dev/null 2>&1 || { echo "Log in first: gh auth login --hostname $host" >&2; return 1; }; }
service_clone() { gh repo clone "$slug" "$1"; }
service_open() {
  local out
  out="$(gh repo view "$slug" --json nameWithOwner,url,defaultBranchRef \
    --jq '[.nameWithOwner, .url, .defaultBranchRef.name] | join(" ")' 2>/dev/null)" || return 1
  read -r slug web default_branch <<< "$out"
}
issue_url() { echo "$web/issues/$1"; }

approved_issues() {
  gh api --paginate "repos/$slug/issues?state=open&labels=approve,$1&per_page=100" \
    --jq ".[] | select(.pull_request == null) | $TRUSTED | .number"
}
linked_states() {
  gh api --paginate "repos/$slug/issues?state=all&labels=construction&per_page=100" \
    --jq ".[] | select(.pull_request == null) | $TRUSTED | select((.body // \"\") | test(\"(^|\\\\n)Inception: #$1([^0-9]|\$)\")) | .state"
}
linked_issues() {
  gh api --paginate "repos/$slug/issues?state=open&labels=construction&per_page=100" \
    --jq ".[] | select(.pull_request == null) | $TRUSTED | select((.body // \"\") | test(\"(^|\\\\n)Inception: #$1([^0-9]|\$)\")) | .number"
}
issue_title() { gh api "repos/$slug/issues/$1" --jq .title; }
issue_body() { gh api "repos/$slug/issues/$1" --jq '.body // ""'; }
issue_state() { gh api "repos/$slug/issues/$1" --jq .state; }
comments_with() {
  gh api --paginate "repos/$slug/issues/$1/comments?per_page=100" \
    --jq ".[] | $TRUSTED | select(.body | contains(\"$2\")) | .id"
}
ready_pr() {
  gh pr list -R "$slug" --head "sotai/$1" --state open --json url,isDraft,isCrossRepository \
    --jq '.[] | select((.isDraft or .isCrossRepository) | not) | .url'
}
change_request() {
  local opened approved
  opened="$(gh pr list -R "$slug" --head "sotai/$1" --state open --json createdAt,isDraft,isCrossRepository \
    --jq '.[] | select((.isDraft or .isCrossRepository) | not) | .createdAt')" || return 1
  [ -n "$opened" ] || return 0
  approved="$(gh api --paginate "repos/$slug/issues/$1/events?per_page=100" \
    --jq '.[] | select(.event == "labeled" and .label.name == "approve") | .created_at')" || return 1
  newer_approval "$opened" "$approved"
}
# On GitHub, the comments on a pull request are those of the issue with its number.
pr_comments_with() { comments_with "$1" "$2"; }
# Reviews, the conversation, and the comments on lines are three separate lists.
pr_comments() {
  local row='(.body | @base64)] | @tsv' some='select((.body // "") != "")'
  gh api --paginate "repos/$slug/issues/$1/comments?per_page=100" \
    --jq ".[] | $TRUSTED | $some | [.created_at, .user.login, \"-\", $row" || return 1
  gh api --paginate "repos/$slug/pulls/$1/reviews?per_page=100" \
    --jq ".[] | $TRUSTED | $some | select(.submitted_at) | [.submitted_at, .user.login, \"-\", $row" || return 1
  gh api --paginate "repos/$slug/pulls/$1/comments?per_page=100" \
    --jq ".[] | $TRUSTED | $some | [.created_at, .user.login, \"\(.path):\(.line // .original_line // \"file\")\", $row"
}

comment_issue() { gh issue comment "$1" -R "$slug" --body "$2" >/dev/null; }
close_issue() { gh issue close "$1" -R "$slug" --comment "$2" >/dev/null; }
remove_approve() { gh issue edit "$1" -R "$slug" --remove-label approve >/dev/null; }
list_labels() { gh label list -R "$slug" --limit 1000 --json name --jq '.[].name'; }
create_label() { gh label create "$1" -R "$slug" --color "$2" --description "$3"; }
