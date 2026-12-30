#!/bin/bash
set -uo pipefail

# Check GitHub API and Releases CDN connectivity dynamically (no hardcoded release tags).
check_connection() {
	local max_attempts=3
	local attempt url auth_args=()

	if [[ -n "${GH_TOKEN:-}" ]]; then
		auth_args=(-H "Authorization: Bearer ${GH_TOKEN}")
	elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
		auth_args=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
	fi

	for attempt in $(seq 1 "$max_attempts"); do
		url=""
		if command -v gh >/dev/null 2>&1 && [[ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]]; then
			url=$(gh api "repos/MorpheApp/morphe-patches/releases/latest" \
				--jq 'first(.assets[] | select(.name | endswith(".mpp")) | .browser_download_url) // empty' 2>/dev/null || true)
		fi

		if [[ -z "$url" ]]; then
			url=$(curl -fsSL --retry 2 --max-time 20 \
				-H "Accept: application/vnd.github+json" \
				"${auth_args[@]}" \
				"https://api.github.com/repos/MorpheApp/morphe-patches/releases/latest" 2>/dev/null \
				| jq -r 'first(.assets[] | select(.name | endswith(".mpp")) | .browser_download_url) // empty' 2>/dev/null || true)
		fi

		if [[ -n "$url" ]] && curl -fsSIL --retry 2 --max-time 20 "$url" >/dev/null 2>&1; then
			[[ -n "${GITHUB_OUTPUT:-}" ]] && echo "internet_error=0" >> "$GITHUB_OUTPUT"
			echo -e "\e[32m[+] GitHub connection OK\e[0m"
			return 0
		fi

		echo -e "\e[33m[!] GitHub connection check attempt $attempt/$max_attempts failed, retrying...\e[0m"
		sleep $((attempt * 3))
	done

	[[ -n "${GITHUB_OUTPUT:-}" ]] && echo "internet_error=1" >> "$GITHUB_OUTPUT"
	echo -e "\e[31m[-] GitHub connection check failed after $max_attempts attempts!\e[0m"
	return 1
}

check_connection
