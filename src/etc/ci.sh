#!/bin/bash
set -euo pipefail

# Check whether an upstream patch release is newer than all expected assets in our rolling release.
# Usage: bash src/etc/ci.sh <owner/repo> <latest|prerelease|tag> "<asset1,asset2,...>"

api_get_json() {
	local path=$1
	local auth_args=()
	if [[ -n "${GH_TOKEN:-}" ]]; then
		auth_args=(-H "Authorization: Bearer ${GH_TOKEN}")
	elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
		auth_args=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
	fi

	if command -v gh >/dev/null 2>&1 && [[ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]]; then
		gh api --paginate "$path" 2>/dev/null | jq -cs 'add // []'
		return ${PIPESTATUS[0]}
	fi

	curl -fsSL --retry 3 --retry-delay 2 --max-time 30 \
		-H "Accept: application/vnd.github+json" \
		"${auth_args[@]}" \
		"https://api.github.com/$path"
}

get_patch_date() {
	local repo=$1 channel=$2
	local json
	if ! json=$(api_get_json "repos/$repo/releases?per_page=100"); then
		echo "::warning::Failed to fetch releases for $repo" >&2
		echo ""
		return 0
	fi

	local updated_at=""
	case "$channel" in
		latest)
			updated_at=$(jq -r '
				[.[] | select(.draft == false and .prerelease == false)
				| .assets[]? | select(.name | test("\\.(jar|rvp|mpp)$"))
				| .updated_at // .created_at // empty] | first // empty
			' <<< "$json" 2>/dev/null || true)
			;;
		prerelease)
			updated_at=$(jq -r '
				[.[] | select(.draft == false and .prerelease == true)
				| .assets[]? | select(.name | test("\\.(jar|rvp|mpp)$"))
				| .updated_at // .created_at // empty] | first // empty
			' <<< "$json" 2>/dev/null || true)
			;;
		*)
			updated_at=$(jq -r --arg tag "$channel" '
				[.[] | select(.draft == false and .tag_name == $tag)
				| .assets[]? | select(.name | test("\\.(jar|rvp|mpp)$"))
				| .updated_at // .created_at // empty] | first // empty
			' <<< "$json" 2>/dev/null || true)
			;;
	esac
	echo "$updated_at"
}

get_output_assets() {
	local ur_repo=$1
	local releases release_id
	if ! releases=$(api_get_json "repos/$ur_repo/releases?per_page=100"); then
		echo '[]'
		return 0
	fi
	release_id=$(jq -r '[.[] | select(.tag_name == "all" and .draft == false) | .id] | first // empty' <<< "$releases" 2>/dev/null || true)
	if [[ -z "$release_id" ]]; then
		echo '[]'
		return 0
	fi
	api_get_json "repos/$ur_repo/releases/$release_id/assets?per_page=100" 2>/dev/null || echo '[]'
}

set_output() {
	local val=$1
	if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
		echo "new_patch=$val" >> "$GITHUB_OUTPUT"
	fi
}

checker() {
	local repo=$1 channel=$2 check_list=$3
	local ur_repo="${repository:-}"

	if [[ -z "$ur_repo" ]]; then
		echo -e "\e[31m[-] repository environment variable is not set\e[0m" >&2
		exit 1
	fi

	local date1
	date1=$(get_patch_date "$repo" "$channel")
	if [[ -z "$date1" || "$date1" == "null" ]]; then
		echo -e "\e[33m[!] No valid upstream patch release timestamp found for $repo ($channel); skipping.\e[0m"
		set_output 0
		return 0
	fi

	local date1_sec
	if ! date1_sec=$(date -u -d "$date1" +%s 2>/dev/null); then
		echo -e "\e[33m[!] Could not parse upstream timestamp '$date1' for $repo; skipping.\e[0m"
		set_output 0
		return 0
	fi

	local output_assets
	output_assets=$(get_output_assets "$ur_repo")

	local needs_build=0
	IFS=',' read -r -a assets_to_check <<< "$check_list"
	for asset in "${assets_to_check[@]}"; do
		asset="${asset#"${asset%%[![:space:]]*}"}"
		asset="${asset%"${asset##*[![:space:]]}"}"
		[[ -z "$asset" ]] && continue

		local date2
		date2=$(jq -r --arg name "$asset" '
			[.[] | select(.name == $name) | .updated_at // empty] | max // empty
		' <<< "$output_assets" 2>/dev/null || true)

		if [[ -z "$date2" || "$date2" == "null" ]]; then
			echo -e "\e[32m[+] Missing asset '$asset' in release 'all' (upstream: $date1)\e[0m"
			needs_build=1
			continue
		fi

		local date2_sec
		date2_sec=$(date -u -d "$date2" +%s 2>/dev/null || echo 0)
		if (( date1_sec > date2_sec )); then
			echo -e "\e[32m[+] Outdated asset '$asset': $date2 < upstream $date1\e[0m"
			needs_build=1
		else
			echo -e "[*] Up to date '$asset': $date2 >= upstream $date1"
		fi
	done

	if [[ "$needs_build" -eq 1 ]]; then
		set_output 1
		echo -e "\e[32mNew patch detected for $repo, building...\e[0m"
	else
		set_output 0
		echo -e "\e[32mAll checked assets up to date for $repo, skipping.\e[0m"
	fi
}

if [[ $# -lt 3 ]]; then
	echo "Usage: $0 <owner/repo> <latest|prerelease|tag> <asset1[,asset2,...]>" >&2
	exit 1
fi

checker "$1" "$2" "$3"
