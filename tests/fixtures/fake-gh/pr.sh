# Sourced by the pr-watch tests. mkpr <file> <n> <state> <oid> <draft> <inq> <checks-json> [mergeoid] [base]
# writes a GraphQL response in the shape scripts/pr-watch queries.
# shellcheck shell=sh disable=SC2034
mkpr() {
  jq -n --argjson n "$2" --arg s "$3" --arg oid "$4" --argjson draft "$5" --argjson inq "$6" \
    --argjson checks "$7" --arg m "${8:-}" --arg base "${9:-main}" '
    {data: {repository: {pullRequest: {
      number: $n, state: $s, isDraft: $draft, isInMergeQueue: $inq, headRefOid: $oid, baseRefName: $base,
      mergeCommit: (if $m == "" then null else {oid: $m} end),
      commits: {nodes: [{commit: {statusCheckRollup: {contexts: {nodes: $checks}}}}]}}}}}' >"$1"
}
# rollup <file> <STATE>: set the overall state, which a token without access to check runs still gets.
rollup() {
  jq --arg s "$2" '.data.repository.pullRequest.commits.nodes[0].commit.statusCheckRollup.state = $s' "$1" >"$1.t" && mv "$1.t" "$1"
}
GREEN='[{"__typename":"CheckRun","name":"validate","status":"COMPLETED","conclusion":"SUCCESS"}]'
RED='[{"__typename":"CheckRun","name":"validate","status":"COMPLETED","conclusion":"FAILURE"}]'
RUNNING='[{"__typename":"CheckRun","name":"validate","status":"IN_PROGRESS","conclusion":null}]'
