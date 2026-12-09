#!/usr/bin/env bash
# Sync GitHub org project #1 (Vlang ML Roadmap in vlang-science) with issue open/closed state.
# Requires: gh auth with scopes read:project, project
set -euo pipefail

PROJECT_ID="PVT_kwDOFdXITc4BvKR5"
STATUS_FIELD="PVTSSF_lADOFdXITc4BvKR5zhtLiwA"
DONE_ID="98236657"
IN_PROGRESS_ID="47fc9ee4"

# Optional: keep these open issues visible as In Progress on the board
IN_PROGRESS_ISSUES="vlang-science/vtl#41 vlang-science/vsl#225 vlang-science/vtl#63"

echo "Fetching Vlang ML Roadmap ($PROJECT_ID) items with pagination..."
items_json=$(gh api graphql --paginate -F projectId="$PROJECT_ID" -f query='
query($projectId: ID!, $endCursor: String) {
  node(id: $projectId) {
    ... on ProjectV2 {
      items(first: 100, after: $endCursor) {
        pageInfo {
          hasNextPage
          endCursor
        }
        nodes {
          id
          content {
            ... on Issue {
              number
              state
              repository {
                nameWithOwner
              }
            }
          }
        }
      }
    }
  }
}')

count_done=0
count_ip=0

while IFS='|' read -r item_id num repo state; do
	[[ -z "$num" || "$num" == "null" ]] && continue
	key="${repo}#${num}"

	if [[ "$state" == "CLOSED" ]]; then
		gh project item-edit --id "$item_id" --project-id "$PROJECT_ID" \
			--field-id "$STATUS_FIELD" --single-select-option-id "$DONE_ID" >/dev/null
		echo "Done: $key"
		count_done=$((count_done + 1))
	elif [[ " ${IN_PROGRESS_ISSUES} " == *" ${key} "* ]]; then
		gh project item-edit --id "$item_id" --project-id "$PROJECT_ID" \
			--field-id "$STATUS_FIELD" --single-select-option-id "$IN_PROGRESS_ID" >/dev/null
		echo "In Progress: $key"
		count_ip=$((count_ip + 1))
	fi
done < <(echo "$items_json" | jq -r '.data.node.items.nodes[] | select(.content.number != null) | "\(.id)|\(.content.number)|\(.content.repository.nameWithOwner)|\(.content.state)"')

echo "Updated: $count_done → Done, $count_ip → In Progress"
