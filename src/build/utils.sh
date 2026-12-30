#!/bin/bash

mkdir -p ./release ./download

# Colored output logs
green_log() {
    echo -e "\e[32m$1\e[0m"
}
red_log() {
    echo -e "\e[31m$1\e[0m"
}
yellow_log() {
    echo -e "\e[33m$1\e[0m"
}

_is_archive() {
    local f=$1 magic
    [[ -s "$f" ]] || return 1
    magic=$(head -c 4 "$f" 2>/dev/null | od -An -tx1 | tr -d ' \n')
    [[ "$magic" == "504b0304" || "$magic" == "504b0506" ]]
}

_verify_zip_if_applicable() {
    local f=$1
    [[ -s "$f" ]] || return 1
    case "$f" in
        *.jar|*.zip|*.apk|*.apkm|*.xapk|*.mpp)
            _is_archive "$f" || return 1
            unzip -tq "$f" >/dev/null 2>&1 || return 1
            ;;
    esac
    return 0
}

_fetch_with_retry() {
    local url=$1 out=$2 max_attempts=${3:-3}
    local attempt
    for attempt in $(seq 1 "$max_attempts"); do
        rm -f "$out"
        if curl -fsSL --retry 2 --connect-timeout 15 --max-time 180 -o "$out" "$url" && _verify_zip_if_applicable "$out"; then
            return 0
        fi
        rm -f "$out"
        if [[ "$attempt" -lt "$max_attempts" ]]; then
            yellow_log "[!] Retry $attempt/$max_attempts downloading $(basename "$out")..."
            sleep $((attempt * 3))
        fi
    done
    red_log "[-] Failed to download valid file: $(basename "$out") from $url"
    return 1
}

# Setup pup for HTML parsing
if [[ ! -x "./pup" ]]; then
    _fetch_with_retry "https://github.com/ericchiang/pup/releases/download/v0.4.0/pup_v0.4.0_linux_amd64.zip" "./pup.zip" 3 || exit 1
    unzip -oq "./pup.zip" -d "./" || { red_log "[-] Failed to extract pup.zip"; exit 1; }
    chmod +x ./pup
    rm -f "./pup.zip"
fi
pup="./pup"

# Setup APKEditor for combining split apks
if ! _verify_zip_if_applicable "./APKEditor.jar"; then
    _fetch_with_retry "https://github.com/REAndroid/APKEditor/releases/download/V1.4.9/APKEditor-1.4.9.jar" "./APKEditor.jar" 3 || exit 1
fi
APKEditor="./APKEditor.jar"

# Find latest user_agent (with safe fallback)
user_agent=$(curl -fsSL --max-time 10 https://www.whatismybrowser.com/guides/the-latest-user-agent/firefox 2>/dev/null \
    | tr '\n' ' ' | sed 's#</tr>#\n#g' | grep 'Firefox (Standard)' \
    | sed -n 's/.*<span class="code">\([^<]*Android[^<]*\)<\/span>.*/\1/p' | head -1) || user_agent=""
if [[ -z "$user_agent" ]]; then
    user_agent='Mozilla/5.0 (Android 16; Mobile; rv:146.0) Gecko/146.0 Firefox/146.0'
fi

#################################################

_gh_api() {
    local endpoint=$1
    local auth_args=()
    if [[ -n "${GH_TOKEN:-}" ]]; then
        auth_args=(-H "Authorization: Bearer ${GH_TOKEN}")
    elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
        auth_args=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
    fi

    if command -v gh >/dev/null 2>&1 && [[ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]]; then
        gh api "$endpoint"
        return $?
    fi

    curl -fsSL --retry 3 --retry-delay 2 --max-time 30 \
        -H "Accept: application/vnd.github+json" \
        "${auth_args[@]}" \
        "https://api.github.com/$endpoint"
}

# Download GitHub release assets with authentication, retries, and archive verification:
dl_gh() {
    local repos=$1 owner=$2 tag=${3:-latest}
    local repo release_json endpoint assets_tsv downloaded=0

    for repo in $repos; do
        if [[ "$tag" == "prerelease" ]]; then
            release_json=$(_gh_api "repos/$owner/$repo/releases?per_page=30") || {
                red_log "[-] Cannot retrieve releases for $owner/$repo"
                exit 1
            }
            release_json=$(jq -ce '[.[] | select(.draft == false and .prerelease == true)][0] // empty' <<< "$release_json") || {
                red_log "[-] No prerelease found for $owner/$repo"
                exit 1
            }
        else
            [[ "$tag" == "latest" ]] && endpoint="latest" || endpoint="tags/$tag"
            release_json=$(_gh_api "repos/$owner/$repo/releases/$endpoint") || {
                red_log "[-] Cannot retrieve $owner/$repo release ($tag)"
                exit 1
            }
        fi

        if [[ -z "$release_json" || "$release_json" == "null" ]]; then
            red_log "[-] No matching release found for $owner/$repo ($tag)"
            exit 1
        fi

        assets_tsv=$(jq -r --arg tag "$tag" '
            .assets[]?
            | select(.name | endswith(".asc") | not)
            | select(($tag != "latest") or (.name | test("dev") | not))
            | [.browser_download_url, .name] | @tsv
        ' <<< "$release_json")

        if [[ -z "$assets_tsv" ]]; then
            red_log "[-] No downloadable assets found for $owner/$repo ($tag)"
            exit 1
        fi

        while IFS=$'\t' read -r url name; do
            [[ -z "$url" || -z "$name" ]] && continue
            if [[ -s "$name" ]] && _verify_zip_if_applicable "$name"; then
                green_log "[+] Using verified existing $name from $owner"
                downloaded=$((downloaded + 1))
                continue
            fi
            green_log "[+] Downloading $name from $owner"
            if command -v gh >/dev/null 2>&1 && [[ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]]; then
                local release_tag
                release_tag=$(jq -r '.tag_name // empty' <<< "$release_json")
                if [[ -n "$release_tag" ]] && gh release download "$release_tag" --repo "$owner/$repo" --pattern "$name" --clobber >/dev/null 2>&1 && _verify_zip_if_applicable "$name"; then
                    downloaded=$((downloaded + 1))
                    continue
                fi
                rm -f "$name"
            fi
            _fetch_with_retry "$url" "$name" 3 || exit 1
            downloaded=$((downloaded + 1))
        done <<< "$assets_tsv"
    done

    if [[ "$downloaded" -eq 0 ]]; then
        red_log "[-] No assets downloaded from $owner/$repos ($tag)"
        exit 1
    fi
}

dl_gl() {
    local repo=$1 owner=$2 tag=${3:-latest}
    local project_path="${owner}%2F${repo}"
    local api_url="https://gitlab.com/api/v4/projects/${project_path}/releases"

    local releases release
    releases=$(curl -fsSL --retry 3 --max-time 30 "$api_url") || {
        red_log "[-] Cannot retrieve GitLab releases for $owner/$repo"
        return 1
    }

    if [[ "$tag" == "latest" ]]; then
        release=$(echo "$releases" | jq -r '[.[] | select(.tag_name | test("-dev") | not)][0]')
    elif [[ "$tag" == "prerelease" ]]; then
        release=$(echo "$releases" | jq -r '[.[] | select(.tag_name | test("-dev"))][0]')
    else
        release=$(curl -fsSL --retry 3 --max-time 30 "$api_url/$tag")
    fi

    if [[ -z "$release" ]] || [[ "$release" == "null" ]]; then
        red_log "[-] No matching release found for $owner/$repo ($tag)"
        return 1
    fi

    echo "$release" | jq -r '.assets.links[] | "\(.direct_asset_url // .url)\t\(.name)"' | \
        while IFS=$'\t' read -r url name; do
            if [[ -n "$url" ]] && [[ "$url" != "null" ]] && [[ $url != *.asc ]]; then
                green_log "[+] Downloading $name from $owner"
                _fetch_with_retry "$url" "$name" 3 || return 1
            fi
        done
}

#################################################

# Get patches list:
get_patches_key() {
	excludePatches=""
	includePatches=""
	excludeLinesFound=false
	includeLinesFound=false

	local patchDir="src/patches/$1"
	local patch_name line1 line2

	sed -i 's/\r$//' "$patchDir/include-patches"
	sed -i 's/\r$//' "$patchDir/exclude-patches"

	while IFS= read -r line1 || [[ -n "$line1" ]]; do
		[[ -z "$line1" ]] && continue
		excludePatches+=" -d \"$line1\""
		excludeLinesFound=true
	done < "$patchDir/exclude-patches"

	while IFS= read -r line2 || [[ -n "$line2" ]]; do
		[[ -z "$line2" ]] && continue
		patch_name="${line2%%|*}"
		patch_opts="${line2#*|}"
		if [[ "$line2" == *"|"* && -n "$patch_opts" ]]; then
			includePatches+=" -e \"$patch_name\" $patch_opts"
		else
			includePatches+=" -e \"$patch_name\""
		fi
		includeLinesFound=true
	done < "$patchDir/include-patches"

	if [ "$excludeLinesFound" = false ]; then
		excludePatches=""
	fi
	if [ "$includeLinesFound" = false ]; then
		includePatches=""
	fi

	export excludePatches
	export includePatches
}

#################################################

_req() {
    local cookie_args=()
    [[ -n "$FS_COOKIES" ]] && cookie_args=(--header "Cookie: $FS_COOKIES")
    if [ "$2" = "-" ]; then
        wget -nv -O "$2" --header="User-Agent: $user_agent" --header="Content-Type: application/octet-stream" --header="Accept-Language: en-US,en;q=0.9" --header="Connection: keep-alive" --header="Upgrade-Insecure-Requests: 1" --header="Cache-Control: max-age=0" --header="Accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8" "${cookie_args[@]}" --keep-session-cookies --timeout=30 "$1" || rm -f "$2"
    else
        wget -nv -O "./download/$2" --header="User-Agent: $user_agent" --header="Content-Type: application/octet-stream" --header="Accept-Language: en-US,en;q=0.9" --header="Connection: keep-alive" --header="Upgrade-Insecure-Requests: 1" --header="Cache-Control: max-age=0" --header="Accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8" "${cookie_args[@]}" --keep-session-cookies --timeout=30 "$1" || rm -f "./download/$2"
    fi
}
req() {
    _req "$1" "$2"
}

detect_version() {
	if [ -z "${version:-}" ] && [ "${lock_version:-0}" != "1" ]; then
		local jar_prefix="morphe-desktop-" patch_glob="*.mpp"
		local jar_file patch_file raw_output
		jar_file=$(ls "${jar_prefix}"*.jar 2>/dev/null | head -1 || true)
		patch_file=$(ls $patch_glob 2>/dev/null | head -1 || true)

		if [[ -z "$jar_file" || -z "$patch_file" ]]; then
			red_log "[-] Missing Morphe CLI jar or patch bundle (*.mpp) for version detection"
			return 1
		fi

		if raw_output=$(java -jar "$jar_file" list-patches --with-packages --with-versions --with-options --patches "$patch_file" 2>&1); then
			version=$(awk -v pkg="$1" '
				BEGIN { found = 0; printing = 0 }
				/^Index:/ { if (printing) exit; found = 0 }
				/Package name: / { if ($3 == pkg) found = 1 }
				/Compatible versions:/ { if (found) printing = 1; next }
				printing && $1 ~ /^[0-9]+\./ { print $1 }
			' <<< "$raw_output" | sort -V | tail -n1)
			version=$(echo "$version" | grep -oP '^\d+(\.\d+)+' || echo "$version")
		else
			yellow_log "[!] Failed to inspect patch compatibility list:"
			echo "$raw_output" | tail -n 10 >&2
			return 1
		fi
	fi
}

verify_stock_apk() {
	local apk=$1 pkg_name=${2:-} selected_version=${3:-} arch=${4:-}
	if ! _is_archive "$apk"; then
		red_log "[-] Invalid or empty APK archive: $apk"
		return 1
	fi
	if [[ -z "$pkg_name" ]]; then
		return 0
	fi
	local aapt_bin=""
	aapt_bin=$(command -v aapt 2>/dev/null || find "${ANDROID_HOME:-/usr/local/lib/android/sdk}/build-tools" -type f -name aapt 2>/dev/null | sort -V | tail -n1 || true)
	if [[ -x "$aapt_bin" ]]; then
		local badging
		badging=$("$aapt_bin" dump badging "$apk" 2>/dev/null) || {
			red_log "[-] aapt failed to inspect $apk"
			return 1
		}
		if ! grep -Fq "package: name='$pkg_name' " <<< "$badging"; then
			red_log "[-] Package mismatch in $apk (expected $pkg_name)"
			return 1
		fi
		if [[ -n "$selected_version" ]] && ! grep -Fq " versionName='$selected_version'" <<< "$badging"; then
			yellow_log "[!] Version mismatch in $apk (expected $selected_version)"
		fi
		if [[ -n "$arch" ]] && grep -q '^native-code:' <<< "$badging" && ! grep '^native-code:' <<< "$badging" | grep -Fq "'$arch'"; then
			red_log "[-] Architecture mismatch in $apk (expected $arch)"
			return 1
		fi
		green_log "[+] Verified $pkg_name ${selected_version:-unknown} ${arch:-universal}"
	fi
	return 0
}

_download_apk_verified() {
	local out_file=$1 dl_url=$2 referer=$3
	local cookie_args=()
	[[ -n "${FS_COOKIES:-}" ]] && cookie_args=(--header "Cookie: $FS_COOKIES")

	rm -f "$out_file"
	if wget -nv -O "$out_file" \
		--header="User-Agent: $user_agent" \
		--header="Accept: */*" \
		--header="Accept-Language: en-US,en;q=0.9" \
		--referer="$referer" \
		"${cookie_args[@]}" \
		--timeout=120 \
		--tries=2 \
		"$dl_url"; then
		if _is_archive "$out_file"; then
			return 0
		fi
		yellow_log "[!] wget downloaded non-archive content ($(wc -c < "$out_file" 2>/dev/null || echo 0) bytes)"
	else
		yellow_log "[!] wget failed for $dl_url, trying curl fallback..."
	fi

	rm -f "$out_file"
	local curl_cookie=()
	[[ -n "${FS_COOKIES:-}" ]] && curl_cookie=(-H "Cookie: $FS_COOKIES")
	if curl -fsSL --http1.1 --retry 2 --connect-timeout 20 --max-time 180 \
		-A "$user_agent" \
		-H "Accept: */*" \
		-H "Accept-Language: en-US,en;q=0.9" \
		-e "$referer" \
		"${curl_cookie[@]}" \
		-o "$out_file" \
		"$dl_url"; then
		if _is_archive "$out_file"; then
			return 0
		fi
		yellow_log "[!] curl downloaded non-archive content ($(wc -c < "$out_file" 2>/dev/null || echo 0) bytes)"
	fi

	rm -f "$out_file"
	return 1
}

_cfb_get() {
	local url=$1
	local max_retries=3
	local attempt response_file headers_file http_code cfb_cookies cfb_ua

	for attempt in $(seq 1 $max_retries); do
		response_file=$(mktemp)
		headers_file=$(mktemp)
		http_code=$(curl -s -o "$response_file" -w '%{http_code}' \
			-D "$headers_file" \
			-G --data-urlencode "url=$url" \
			--connect-timeout 15 \
			--max-time 120 \
			"http://localhost:8000/html" || echo "000")
		if [[ "$http_code" == "200" ]]; then
			html=$(cat "$response_file")
			if [[ -n "$html" ]]; then
				export FS_COOKIES
				cfb_cookies=$(grep -i '^x-cf-bypasser-cookies:' "$headers_file" 2>/dev/null | head -1 | cut -d':' -f2- | tr -d '\r' | xargs || true)
				[[ -n "$cfb_cookies" ]] && FS_COOKIES="$cfb_cookies"
				cfb_ua=$(grep -i '^x-cf-bypasser-user-agent:' "$headers_file" 2>/dev/null | head -1 | cut -d':' -f2- | tr -d '\r' | xargs || true)
				[[ -n "$cfb_ua" ]] && user_agent="$cfb_ua"
				rm -f "$response_file" "$headers_file"
				return 0
			fi
			yellow_log "[!] CFB attempt $attempt/$max_retries returned empty body: $url"
		else
			local snippet
			snippet=$(head -c 200 "$response_file" 2>/dev/null | tr '\n\r' ' ' || true)
			yellow_log "[!] CFB attempt $attempt/$max_retries: HTTP $http_code: $url ${snippet:+($snippet)}"
		fi
		rm -f "$response_file" "$headers_file"
		if [[ "$attempt" -lt "$max_retries" ]]; then
			sleep $((attempt * 5))
		fi
	done
	return 1
}

_fs_get() {
	local url=$1
	local max_retries=2
	local attempt response status fs_ua
	for attempt in $(seq 1 $max_retries); do
		response=$(curl -s --connect-timeout 10 --max-time 45 -X POST 'http://localhost:8191/v1' \
			-H 'Content-Type: application/json' \
			-d "{\"cmd\":\"request.get\",\"url\":\"$url\",\"maxTimeout\":25000}" || true)
		status=$(echo "$response" | jq -r '.status // empty' 2>/dev/null || true)
		if [[ "$status" == "ok" ]]; then
			html=$(echo "$response" | jq -r '.solution.response // empty' 2>/dev/null || true)
			if [[ -n "$html" ]]; then
				export FS_COOKIES
				FS_COOKIES=$(echo "$response" | jq -r '[.solution.cookies[]? | .name + "=" + .value] | join("; ")' 2>/dev/null || true)
				fs_ua=$(echo "$response" | jq -r '.solution.userAgent // empty' 2>/dev/null || true)
				[[ -n "$fs_ua" ]] && user_agent="$fs_ua"
				return 0
			fi
		fi
		yellow_log "[!] FlareSolverr attempt $attempt/$max_retries failed: $url"
		if [[ "$attempt" -lt "$max_retries" ]]; then
			sleep 4
		fi
	done
	red_log "[-] FlareSolverr failed after $max_retries attempts: $url"
	return 1
}

_cf_get() {
	_cfb_get "$@" && return 0
	yellow_log "[!] CFB failed for $1, falling back to FlareSolverr"
	_fs_get "$@"
}

get_apk() {
	local pkg_name=$1 apk_name=$2
	local pkg_type=${3:-apk} arch=${4:-} dpi=${5:-} minver=${6:-}
	local allow_near_version=${near_version:-0}
	unset near_version
	local base_url="https://www.apkmirror.com"
	local html=""

	local apps_json="./src/build/helper/apps.json"
	local list_url
	local example_urls=()
	list_url=$(jq -r --arg pkg "$pkg_name" '.apkmirror[$pkg].list_url // empty' "$apps_json")
	while IFS= read -r example_url; do
		[[ -n "$example_url" ]] && example_urls+=("$example_url")
	done < <(jq -r --arg pkg "$pkg_name" '.apkmirror[$pkg] | .example_url, .example_url2 // empty' "$apps_json")

	if [[ -z "$list_url" ]]; then
		red_log "[-] Package $pkg_name not found in apps.json"
		return 1
	fi

	local base_apk
	if [[ "$pkg_type" == "bundle" ]] || [[ "$pkg_type" == "bundle_extract" ]]; then
		base_apk="$apk_name.apkm"
	else
		base_apk="$apk_name.apk"
	fi

	detect_version "$pkg_name"
	version=$(printf '%s\n' "$version" "$prefer_version" | sort -V | tail -n1)
	unset prefer_version
	export version

	green_log "[+] Detected version: ${version:-latest} [$pkg_name]"
	green_log "[+] Downloading $apk_name (type=$pkg_type arch=${arch:-any} dpi=$dpi)"

	local version_href=""

	if [[ ${#example_urls[@]} -gt 0 && -n "$version" ]]; then
		local example_url slug_ver target_ver
		for example_url in "${example_urls[@]}"; do
			version_href="${example_url#$base_url}"
			slug_ver=$(echo "$version_href" | grep -oP '\d+(-\d+)+' | tail -1)
			target_ver=$(echo "$version" | tr '.' '-' | grep -oP '\d+(-\d+)+')
			if [[ -n "$slug_ver" ]]; then
				version_href="${version_href/$slug_ver/$target_ver}"
			fi

			echo "$base_url$version_href"
			if _cf_get "$base_url$version_href" && [[ "$html" != *"Page Not Found"* && "$html" != *"404 Whoops"* ]]; then
				break
			fi
			version_href=""
		done
	fi

	if [[ -z "$version_href" ]]; then
		_cf_get "$list_url" || return 1

		version_href=$(echo "$html" | $pup 'h5.appRowTitle a.fontBlack json{}' | \
			jq -r '.[] | select(.text | test("(?i)beta|alpha") | not) | .href' | head -1)
		[[ -z "$version_href" ]] && \
			version_href=$(echo "$html" | $pup 'h5.appRowTitle a.fontBlack attr{href}' | head -1)

		if [[ -z "$version_href" ]]; then
			red_log "[-] Could not find release on APKMirror"
			return 1
		fi

		if [[ -n "$version" ]]; then
			local slug_ver
			slug_ver=$(echo "$version_href" | grep -oP '\d+(-\d+)+' | tail -1)
			local target_ver
			target_ver=$(echo "$version" | tr '.' '-' | grep -oP '\d+(-\d+)+')
			if [[ -n "$slug_ver" ]]; then
				version_href="${version_href/$slug_ver/$target_ver}"
			fi
		fi

		echo "$base_url$version_href"

		_cf_get "$base_url$version_href" || return 1
	fi

	if [[ "$html" == *"Page Not Found"* ]] || [[ "$html" == *"404 Whoops"* ]]; then
		yellow_log "[!] Version page not found, searching uploads pages..."
		local target_ver_dot="$version"
		local near_version_href="" near_version_value=""
		version_href=""
		for page_num in $(seq 1 10); do
			local page_url="$list_url"
			if [[ $page_num -gt 1 ]]; then
				page_url="${list_url%%\?*}/page/$page_num/?${list_url#*\?}"
			fi
			_cf_get "$page_url" || return 1
			if [[ -n "$target_ver_dot" ]]; then
				version_href=$(echo "$html" | $pup 'h5.appRowTitle a.fontBlack json{}' | \
					jq -r --arg v "$target_ver_dot" '.[] | select(.text | contains($v)) | .href' | head -1)
				if [[ -z "$version_href" && "$allow_near_version" == "1" ]]; then
					local release_text release_href release_version
					while IFS=$'\t' read -r release_text release_href; do
						release_version=$(echo "$release_text" | grep -oP '\d+(\.\d+)+' | tail -1)
						[[ -z "$release_version" ]] && continue
						if [[ "$(printf '%s\n' "$release_version" "$target_ver_dot" | sort -V | tail -n1)" == "$target_ver_dot" && "$release_version" != "$target_ver_dot" ]]; then
							if [[ -z "$near_version_value" || "$(printf '%s\n' "$near_version_value" "$release_version" | sort -V | tail -n1)" == "$release_version" ]]; then
								near_version_value="$release_version"
								near_version_href="$release_href"
							fi
						fi
					done < <(echo "$html" | $pup 'h5.appRowTitle a.fontBlack json{}' | \
						jq -r '.[] | select(.text | test("(?i)beta|alpha") | not) | [.text, .href] | @tsv')
				fi
			else
				version_href=$(echo "$html" | $pup 'h5.appRowTitle a.fontBlack json{}' | \
					jq -r '.[] | select(.text | test("(?i)beta|alpha") | not) | .href' | head -1)
			fi
			[[ -n "$version_href" ]] && break
		done
		if [[ -z "$version_href" && -n "$near_version_href" ]]; then
			version_href="$near_version_href"
			version="$near_version_value"
			export version
			yellow_log "[!] Exact version $target_ver_dot unavailable; using nearest lower version $version"
		fi
		if [[ -z "$version_href" ]]; then
			red_log "[-] Could not find version on APKMirror"
			return 1
		fi
		echo "$base_url$version_href"
		_cf_get "$base_url$version_href" || return 1
	fi

	local type_badge="APK"
	[[ "$pkg_type" == "bundle" || "$pkg_type" == "bundle_extract" ]] && type_badge="BUNDLE"

	local vtable_html rows variant_href=""
	vtable_html=$(echo "$html" | $pup 'div.variants-table')
	rows=$(echo "$vtable_html" | tr '\n' ' ' | sed 's/<div class="table-row/\n<div class="table-row/g')

	local dpi_fallback=("120-640dpi" "120-480dpi" "480-640dpi" "480dpi")
	local type_attempts=("$type_badge")
	if [[ "$type_badge" == "BUNDLE" ]]; then
		type_attempts+=("APK")
	else
		type_attempts+=("BUNDLE")
	fi

	local matched_type=""
	local variant_page_loaded=false
	for try_type in "${type_attempts[@]}"; do
		local filtered_rows
		filtered_rows=$(echo "$rows" | grep -iP "apkm-badge[^>]*>\s*$try_type\s*<")
		[[ -n "$arch" ]] && filtered_rows=$(echo "$filtered_rows" | grep -i "$arch")
		[[ -n "$minver" ]] && filtered_rows=$(echo "$filtered_rows" | grep -i "$minver")

		if [[ -n "$dpi" ]]; then
			local dpi_filtered
			dpi_filtered=$(echo "$filtered_rows" | grep -i "$dpi")
			if [[ -z "$dpi_filtered" ]]; then
				for fb_dpi in "${dpi_fallback[@]}"; do
					dpi_filtered=$(echo "$filtered_rows" | grep -i "$fb_dpi")
					[[ -n "$dpi_filtered" ]] && { yellow_log "[!] DPI fallback: $dpi -> $fb_dpi"; break; }
				done
			fi
			filtered_rows="$dpi_filtered"
		fi

		variant_href=$(echo "$filtered_rows" | grep -oP 'accent_color[^>]*href="\K[^"]+' | head -1)
		if [[ -n "$variant_href" ]]; then
			matched_type="$try_type"
			[[ "$try_type" != "$type_badge" ]] && yellow_log "[!] Type fallback: $type_badge -> $try_type"
			break
		fi
	done

	if [[ -z "$variant_href" ]]; then
		local direct_apk_href
		direct_apk_href=$(echo "$html" | $pup 'a.downloadButton attr{href}' | grep 'forcebaseapk' | head -1)
		if [[ -n "$direct_apk_href" && -z "$arch" && -z "$dpi" && -z "$minver" ]]; then
			matched_type="APK"
			variant_page_loaded=true
			[[ "$type_badge" != "APK" ]] && yellow_log "[!] Type fallback: $type_badge -> APK"
			yellow_log "[!] APKMirror redirected directly to the APK download page"
		else
			red_log "[-] Could not find variant (type=$type_badge arch=${arch:-any} dpi=$dpi)"
			return 1
		fi
	fi
	if [[ "$variant_page_loaded" == false ]]; then
		variant_href=$(echo "$variant_href" | sed 's/&amp;/\&/g')
		echo "$base_url$variant_href"
	fi

	if [[ "$matched_type" == "BUNDLE" ]]; then
		base_apk="$apk_name.apkm"
	else
		base_apk="$apk_name.apk"
	fi

	if [[ "$variant_page_loaded" == false ]]; then
		_cf_get "$base_url$variant_href" || return 1
	fi

	local dl_btn_href
	local all_dl_btns
	all_dl_btns=$(echo "$html" | $pup 'a.downloadButton attr{href}')
	if [[ "$matched_type" == "BUNDLE" ]]; then
		dl_btn_href=$(echo "$all_dl_btns" | grep -v 'forcebaseapk' | head -1)
		[[ -z "$dl_btn_href" ]] && dl_btn_href=$(echo "$all_dl_btns" | head -1)
	else
		dl_btn_href=$(echo "$all_dl_btns" | grep 'forcebaseapk' | head -1)
		[[ -z "$dl_btn_href" ]] && dl_btn_href=$(echo "$all_dl_btns" | head -1)
	fi

	if [[ -z "$dl_btn_href" ]]; then
		red_log "[-] Could not find download button"
		return 1
	fi
	dl_btn_href=$(echo "$dl_btn_href" | sed 's/&amp;/\&/g')

	_cf_get "$base_url$dl_btn_href" || return 1

	local final_href
	final_href=$(echo "$html" | $pup 'a#download-link attr{href}' | head -1)
	[[ -z "$final_href" ]] && \
		final_href=$(echo "$html" | grep -oP 'id="download-link"[^>]*href="\K[^"]+' | head -1)

	if [[ -z "$final_href" ]]; then
		red_log "[-] Could not find final download link"
		return 1
	fi
	final_href=$(echo "$final_href" | sed 's/&amp;/\&/g')

	echo "$base_url$final_href"
	local dl_ok=0 dl_attempt
	for dl_attempt in 1 2 3; do
		if _download_apk_verified "./download/$base_apk" "$base_url$final_href" "$base_url$dl_btn_href"; then
			dl_ok=1
			break
		fi
		if [[ "$dl_attempt" -lt 3 ]]; then
			yellow_log "[!] APK download attempt $dl_attempt/3 failed or invalid for $apk_name; refreshing session..."
			sleep $((dl_attempt * 4))
			_cf_get "$base_url$dl_btn_href" || continue
			final_href=$(echo "$html" | $pup 'a#download-link attr{href}' | head -1)
			[[ -z "$final_href" ]] && \
				final_href=$(echo "$html" | grep -oP 'id="download-link"[^>]*href="\K[^"]+' | head -1)
			if [[ -z "$final_href" ]]; then
				yellow_log "[!] Could not find refreshed final download link"
				continue
			fi
			final_href=$(echo "$final_href" | sed 's/&amp;/\&/g')
		fi
	done

	if [[ "$dl_ok" -eq 1 ]]; then
		green_log "[+] Successfully downloaded valid archive for $apk_name ($(du -h "./download/$base_apk" | cut -f1))"
	else
		red_log "[-] Failed to download valid APK/APKM archive for $apk_name after 3 attempts"
		rm -f "./download/$base_apk"
		return 1
	fi

	if [[ "$matched_type" == "BUNDLE" ]]; then
		if [[ "$pkg_type" == "bundle_extract" && "$type_badge" == "BUNDLE" ]]; then
			local extract_dir="./download/$(basename "$base_apk" .apkm)"
			rm -rf "$extract_dir"
			mkdir -p "$extract_dir"
			if ! unzip -oq "./download/$base_apk" -d "$extract_dir"; then
				red_log "[-] Failed to extract bundle ./download/$base_apk"
				return 1
			fi
		else
			green_log "[+] Merge splits apk to standalone apk"
			local merge_log
			merge_log=$(mktemp)
			if ! java -jar "$APKEditor" m -i "./download/$apk_name.apkm" -o "./download/$apk_name.apk" >"$merge_log" 2>&1 || ! _is_archive "./download/$apk_name.apk"; then
				red_log "[-] APKEditor failed to merge ./download/$apk_name.apkm"
				tail -n 20 "$merge_log" >&2 || true
				rm -f "$merge_log" "./download/$apk_name.apk"
				return 1
			fi
			rm -f "$merge_log"
		fi
	fi

	if [[ -f "./download/$apk_name.apk" ]]; then
		verify_stock_apk "./download/$apk_name.apk" "$pkg_name" "${version:-}" "$arch" || return 1
	fi
}

get_apkpure() {
	local pkg_name=$1 apk_name=$2 pkg_type=${3:-apk}
	local html=""

	local apps_json="./src/build/helper/apps.json"
	local base_download_url
	base_download_url=$(jq -r --arg pkg "$pkg_name" '.apkpure[$pkg].download_url // empty' "$apps_json")

	if [[ -z "$base_download_url" ]]; then
		red_log "[-] Package $pkg_name not found in apps.json (apkpure)"
		return 1
	fi

	detect_version "$pkg_name"
	version=$(printf '%s\n' "$version" "$prefer_version" | sort -V | tail -n1)
	unset prefer_version
	export version

	if [[ "$pkg_type" == "bundle" ]] || [[ "$pkg_type" == "bundle_extract" ]]; then
		local base_apk="$apk_name.xapk"
	else
		local base_apk="$apk_name.apk"
	fi

	local dl_page_url
	if [[ -n "$version" ]]; then
		dl_page_url="${base_download_url%/}/$version"
	else
		dl_page_url="$base_download_url"
	fi

	green_log "[+] Downloading $apk_name from APKPure (type=$pkg_type)"
	echo "$dl_page_url"

	_cf_get "$dl_page_url" || return 1

	if [[ -z "$version" ]]; then
		version=$(echo "$html" | $pup 'h2 text{}' | grep -oP '\d+(\.\d+)+' | head -1)
	fi
	green_log "[+] Version: $version"

	local download_url
	download_url=$(echo "$html" | $pup 'a#download_link attr{href}' | head -1)
	[[ -z "$download_url" ]] && \
		download_url=$(echo "$html" | grep -oP '<a[^>]+id="download_link"[^>]+href="\Khttps://[^"]+' | head -1)

	if [[ -z "$download_url" ]]; then
		red_log "[-] Could not find download link on APKPure"
		return 1
	fi
	echo "$download_url"

	if _download_apk_verified "./download/$base_apk" "$download_url" "$dl_page_url"; then
		green_log "[+] Successfully downloaded valid archive for $apk_name ($(du -h "./download/$base_apk" | cut -f1))"
	else
		red_log "[-] Failed to download valid archive for $apk_name from APKPure"
		rm -f "./download/$base_apk"
		return 1
	fi
	if [[ "$pkg_type" == "bundle" ]]; then
		if unzip -l "./download/$base_apk" 2>/dev/null | grep -q '\.apk$'; then
			green_log "[+] Merge splits apk to standalone apk"
			local merge_log
			merge_log=$(mktemp)
			if ! java -jar "$APKEditor" m -i "./download/$apk_name.xapk" -o "./download/$apk_name.apk" >"$merge_log" 2>&1 || ! _is_archive "./download/$apk_name.apk"; then
				red_log "[-] Failed to merge $apk_name.xapk to standalone apk"
				tail -n 20 "$merge_log" >&2 || true
				rm -f "$merge_log" "./download/$apk_name.apk"
				return 1
			fi
			rm -f "$merge_log"
		elif unzip -l "./download/$base_apk" 2>/dev/null | grep -q 'AndroidManifest.xml'; then
			green_log "[+] File is already a standalone APK, renaming"
			mv "./download/$base_apk" "./download/$apk_name.apk"
		else
			red_log "[-] Unknown file format for $base_apk"
			return 1
		fi
	elif [[ "$pkg_type" == "bundle_extract" ]]; then
		local extract_dir="./download/$(basename "$base_apk" .xapk)"
		rm -rf "$extract_dir"
		mkdir -p "$extract_dir"
		unzip -oq "./download/$base_apk" -d "$extract_dir" || {
			red_log "[-] Failed to extract $base_apk"
			return 1
		}
	fi
}

# Download APK from Google Play Store via AuroraStore anonymous auth
get_apk_chplay() {
	local pkg_name=$1 apk_name=$2
	local pkg_type=${3:-apk} dispenser_url=${4:-}

	local helper_script="./src/build/helper/ggplay_dl/ggplay_dl.py"

	green_log "[+] Downloading $apk_name from Google Play (Ch Play) [$pkg_name]"

	local dispenser_arg=""
	[[ -n "$dispenser_url" ]] && dispenser_arg="--dispenser $dispenser_url"

	local result
	result=$(python "$helper_script" "$pkg_name" "./download/$apk_name.apk" $dispenser_arg 2>&1)
	local exit_code=$?

	local logs
	logs=$(echo "$result" | grep -v '^{' | grep -v '^}')
	local json_result
	json_result=$(echo "$result" | grep '^{')

	if [[ $exit_code -ne 0 ]]; then
		red_log "[-] Failed to download $apk_name from Google Play"
		[[ -n "$logs" ]] && echo "$logs" >&2
		return 1
	fi

	local success
	success=$(echo "$json_result" | jq -r '.success // false' 2>/dev/null)
	if [[ "$success" != "true" ]]; then
		local error_msg
		error_msg=$(echo "$json_result" | jq -r '.error // "Unknown error"' 2>/dev/null)
		red_log "[-] Download failed: $error_msg"
		return 1
	fi

	local dl_size
	dl_size=$(echo "$json_result" | jq -r '.size // 0' 2>/dev/null)
	local is_split
	is_split=$(echo "$json_result" | jq -r '.isSplit // false' 2>/dev/null)

	green_log "[+] Successfully downloaded $apk_name (${dl_size} bytes)"

	if [[ "$is_split" == "true" ]]; then
		if [[ "$pkg_type" == "bundle_extract" ]]; then
			green_log "[+] Extracting split APKs"
			unzip "./download/$apk_name.apk" -d "./download/$apk_name" > /dev/null 2>&1
		else
			green_log "[+] Merging split APKs to standalone apk"
			java -jar $APKEditor m -i "./download/$apk_name.apk" -o "./download/$apk_name.apk.merged" > /dev/null 2>&1
			if [[ -f "./download/$apk_name.apk.merged" ]]; then
				mv "./download/$apk_name.apk.merged" "./download/$apk_name.apk"
			fi
		fi
	fi
}

# Download files from Telegram channel/group
# Required secret in github setting TDL_BACKUP base64 backup file from https://docs.iyear.me/tdl/more/cli/tdl_backup/
# You must login your telegram (recommend use clone account) before backup https://docs.iyear.me/tdl/getting-started/quick-start/#login
telegram_dl() {
	local chat_id="$1" num_posts="$2" file_pattern="$3" out_name="$4"

	if [[ ! -f "./tdl" ]]; then
		green_log "[+] Downloading tdl from iyear"
		local tdl_url
		tdl_url=$(wget -qO- "https://api.github.com/repos/iyear/tdl/releases/latest" \
			| jq -r '.assets[] | select(.name | test("Linux_64bit\\.tar\\.gz$")) | .browser_download_url')
		wget -q -O ./tdl.tar.gz "$tdl_url"
		if [[ ! -f "./tdl.tar.gz" ]]; then
			red_log "[-] Failed to download tdl"
			return 1
		fi
		tar -xzf ./tdl.tar.gz tdl
		rm -f ./tdl.tar.gz
		chmod +x ./tdl
	fi

	echo "$TDL_BACKUP" | base64 -d > ./backup.tdl
	./tdl recover --file ./backup.tdl > /dev/null 2>&1
	rm -f ./backup.tdl

	local ext="${file_pattern##*.}"
	local filter="Media.Name endsWith '.$ext'"

	green_log "[+] Downloading from Telegram chat $chat_id last $num_posts posts matching '$file_pattern'"

	./tdl chat export -c "$chat_id" -T last -i "$num_posts" -f "$filter" -o ./tg_export.json > /dev/null 2>&1
	if [[ ! -f "./tg_export.json" ]]; then
		red_log "[-] Failed to export messages from Telegram"
		return 1
	fi

	jq '.messages = [.messages[0]]' ./tg_export.json > ./tg_export_one.json
	mv ./tg_export_one.json ./tg_export.json

	local tmp_dir="./tg_tmp_$$"
	mkdir -p "$tmp_dir"
	./tdl dl -f ./tg_export.json -d "$tmp_dir" > /dev/null 2>&1

	local dl_file
	dl_file=$(find "$tmp_dir" -type f | head -1)
	if [[ -n "$dl_file" ]]; then
		green_log "[+] Downloaded: $(basename "$dl_file")"
		mv "$dl_file" "./download/$out_name"
		rm -rf "$tmp_dir" ./tg_export.json
	else
		red_log "[-] Telegram download failed"
		rm -rf "$tmp_dir" ./tg_export.json
		return 1
	fi
}

#################################################

#################################################

# Record build metadata for README and release info
record_build_metadata() {
	local app_name=$1
	local pkg_name=${2:-}
	mkdir -p ./release/metadata
	local patch_file patch_version app_version
	patch_file=$(ls *.mpp 2>/dev/null | head -1)
	patch_version=$(echo "$patch_file" | grep -oP '\d+(\.\d+)+' | head -1)
	app_version="${version:-}"

	# Try extracting directly from APK using aapt if available
	local aapt_bin
	aapt_bin=$(command -v aapt || find "${ANDROID_HOME:-/usr/local/lib/android/sdk}/build-tools" -name aapt 2>/dev/null | head -1)
	if [ -n "$aapt_bin" ]; then
		local target_apk=""
		if [ -f "./download/$app_name.apk" ]; then
			target_apk="./download/$app_name.apk"
		elif [ -f "./release/$app_name-morphe.apk" ]; then
			target_apk="./release/$app_name-morphe.apk"
		fi
		if [ -n "$target_apk" ]; then
			local dump_ver
			dump_ver=$("$aapt_bin" dump badging "$target_apk" 2>/dev/null | sed -n "s/.*versionName='\([^']*\)'.*/\1/p")
			[ -n "$dump_ver" ] && app_version="$dump_ver"
		fi
	fi

	cat <<EOF > "./release/metadata/$app_name.env"
APP_NAME="$app_name"
PKG_NAME="$pkg_name"
APP_VERSION="$app_version"
PATCH_VERSION="$patch_version"
BUILD_TIME="$(date -u +"%Y-%m-%d %H:%M UTC")"
EOF
	green_log "[+] Recorded metadata for $app_name: App Version=${app_version:-unknown}, Patch Version=${patch_version:-unknown}"
}

_verify_input_apk() {
	local apk=$1
	if [ ! -f "$apk" ]; then
		red_log "[-] Not found $apk"
		exit 1
	fi
	if ! _is_archive "$apk"; then
		red_log "[-] Input APK is empty or corrupted (not a valid ZIP/APK): $apk"
		exit 1
	fi
}

_verify_release_apk() {
	local out_apk=$1
	if [ ! -f "$out_apk" ] || ! _is_archive "$out_apk"; then
		red_log "[-] Expected patched APK is missing or invalid: $out_apk"
		rm -f "$out_apk"
		exit 1
	fi
	green_log "[+] Verified patched APK: $out_apk ($(du -h "$out_apk" | cut -f1))"
}

# Patching apps with CLI:
patch() {
	green_log "[+] Patching $1 ($2):"
	local in_apk="./download/$1.apk"
	local out_apk="./release/$1-$2.apk"
	_verify_input_apk "$in_apk"
	echo "Patching with Morphe"
	local jar_file patch_file
	jar_file=$(ls morphe-desktop-*.jar 2>/dev/null | head -1 || true)
	patch_file=$(ls *.mpp 2>/dev/null | head -1 || true)
	if [[ -z "$jar_file" || -z "$patch_file" ]]; then
		red_log "[-] Missing Morphe CLI jar or *.mpp patch bundle"
		exit 1
	fi
	rm -f "$out_apk"
	local -a env_clean=(env -u CI -u GITHUB_ACTION -u GITHUB_ACTIONS -u GITHUB_ACTOR -u GITHUB_ENV -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u GITHUB_HEAD_REF -u GITHUB_JOB -u GITHUB_REF -u GITHUB_REPOSITORY -u GITHUB_RUN_ID -u GITHUB_RUN_NUMBER -u GITHUB_SHA -u GITHUB_WORKFLOW -u GITHUB_WORKSPACE -u RUN_ID -u RUN_NUMBER)
	if ! eval "${env_clean[*]} java -jar \"$jar_file\" patch -p \"$patch_file\" --options-file \"./src/options/$2.json\" --out=\"$out_apk\" ${excludePatches:-}${includePatches:-} --keystore=./src/keystore/morphe.keystore --force --continue-on-error \"$in_apk\""; then
		red_log "[-] Morphe patch failed for $1 ($2)"
		rm -f "$out_apk"
		exit 1
	fi
	_verify_release_apk "$out_apk"
	unset excludePatches
	unset includePatches
}

patch_multi() {
	green_log "[+] Patching $1 ($2):"
	local in_apk="./download/$1.apk"
	local out_apk="./release/$1-$2.apk"
	_verify_input_apk "$in_apk"
	echo "Patching with Morphe"
	local jar_file mpp_args=""
	jar_file=$(ls morphe-desktop-*.jar 2>/dev/null | head -1 || true)
	if [[ -z "$jar_file" ]]; then
		red_log "[-] Missing Morphe CLI jar"
		exit 1
	fi
	for mpp_file in *.mpp; do
		[ -f "$mpp_file" ] || continue
		mpp_args="$mpp_args -p \"$mpp_file\"${excludePatches:-}${includePatches:-}"
	done
	if [[ -z "$mpp_args" ]]; then
		red_log "[-] No *.mpp patch bundles found"
		exit 1
	fi
	rm -f "$out_apk"
	local -a env_clean=(env -u CI -u GITHUB_ACTION -u GITHUB_ACTIONS -u GITHUB_ACTOR -u GITHUB_ENV -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u GITHUB_HEAD_REF -u GITHUB_JOB -u GITHUB_REF -u GITHUB_REPOSITORY -u GITHUB_RUN_ID -u GITHUB_RUN_NUMBER -u GITHUB_SHA -u GITHUB_WORKFLOW -u GITHUB_WORKSPACE -u RUN_ID -u RUN_NUMBER)
	if ! eval "${env_clean[*]} java -jar \"$jar_file\" patch $mpp_args --options-file \"./src/options/$2.json\" --out=\"$out_apk\" --keystore=./src/keystore/morphe.keystore --force --continue-on-error \"$in_apk\""; then
		red_log "[-] Morphe multi-patch failed for $1 ($2)"
		rm -f "$out_apk"
		exit 1
	fi
	_verify_release_apk "$out_apk"
	unset excludePatches
	unset includePatches
}


lspatch() {
	green_log "[+] Patching $1:"
	if [ -f "./download/$1.apk" ]; then
		local module
		if [[ "$2" == *.apk ]]; then
			local -a matches=($2)
			module="${matches[0]}"
		else
			module="$2.apk"
		fi
		if [[ ! -f "$module" ]]; then
			red_log "[-] Module not found: $2"
			return 1
		fi
		java -jar lspatch-*-release.jar ./download/$1.apk -k ./src/keystore/lspatch-signing.p12 "morphe" "fiorenmas" "morphe" $4 -m "$module" -o ./release/
		mv ./release/$1-*-lspatched.apk ./release/$1-$3.apk
		unset version
		unset lock_version
	else
		red_log "[-] Not found $1.apk"
		exit 1
	fi
}

npatch() {
	green_log "[+] Patching $1:"
	if [ -f "./download/$1.apk" ]; then
		local module
		if [[ "$2" == *.apk ]]; then
			local -a matches=($2)
			module="${matches[0]}"
		else
			module="$2.apk"
		fi
		if [[ ! -f "$module" ]]; then
			red_log "[-] Module not found: $2"
			return 1
		fi
		java -jar jar*.jar ./download/$1.apk -k ./src/keystore/fiorenmas.ks "fiorenmas" "morphe" "fiorenmas" $4 -m "$module" -o ./release/
		mv ./release/$1-*-npatched.apk ./release/$1-$3.apk
		unset version
		unset lock_version
	else
		red_log "[-] Not found $1.apk"
		exit 1
	fi
}
#################################################

split_editor() {
    local merge_log
    if [[ -z "${3:-}" || -z "${4:-}" ]]; then
        green_log "[+] Merge splits apk to standalone apk"
        merge_log=$(mktemp)
        if ! java -jar "$APKEditor" m -i "./download/$1" -o "./download/$1.apk" >"$merge_log" 2>&1 || ! _is_archive "./download/$1.apk"; then
            red_log "[-] APKEditor failed to merge ./download/$1"
            tail -n 20 "$merge_log" >&2 || true
            rm -f "$merge_log" "./download/$1.apk"
            return 1
        fi
        rm -f "$merge_log"
        return 0
    fi
    IFS=' ' read -r -a include_files <<< "$4"
    rm -rf "./download/$2"
    mkdir -p "./download/$2"
    for file in "./download/$1"/*.apk; do
        [ -f "$file" ] || continue
        filename=$(basename "$file")
        basename_no_ext="${filename%.apk}"
        if [[ "$filename" == "base.apk" ]]; then
            cp -f "$file" "./download/$2/"
            continue
        fi
        if [[ "$3" == "include" ]]; then
            if [[ " ${include_files[*]} " =~ " ${basename_no_ext} " ]]; then
                cp -f "$file" "./download/$2/"
            fi
        elif [[ "$3" == "exclude" ]]; then
            if [[ ! " ${include_files[*]} " =~ " ${basename_no_ext} " ]]; then
                cp -f "$file" "./download/$2/"
            fi
        fi
    done

    green_log "[+] Merge splits apk to standalone apk"
    merge_log=$(mktemp)
    if ! java -jar "$APKEditor" m -i "./download/$2" -o "./download/$2.apk" >"$merge_log" 2>&1 || ! _is_archive "./download/$2.apk"; then
        red_log "[-] APKEditor failed to merge ./download/$2"
        tail -n 20 "$merge_log" >&2 || true
        rm -f "$merge_log" "./download/$2.apk"
        return 1
    fi
    rm -f "$merge_log"
}

#################################################

archs=("arm64-v8a" "armeabi-v7a" "x86_64" "x86")
libs=("armeabi-v7a x86_64 x86" "arm64-v8a x86_64 x86" "armeabi-v7a arm64-v8a x86" "armeabi-v7a arm64-v8a x86_64")

# Remove unused architectures directly
apk_editor() {
	local apk="$1" keep="$2"; shift 2
	local dir="./download/$apk"
	rm -rf "$dir" && unzip -q "./download/$apk.apk" -d "$dir" || return 1
	for r in "$@"; do rm -rf "$dir/lib/$r"; done
	(cd "$dir" && zip -qr "../$apk-$keep.apk" .)
}

# Split architectures using Morphe cli
split_arch() {
	local arch="${archs[i]}"
	local in_apk="./download/$1.apk"
	local out_apk="./release/$1-$arch-$2.apk"
	green_log "[+] Splitting $1 to $arch ($2):"
	_verify_input_apk "$in_apk"
	local jar_file patch_file
	jar_file=$(ls morphe-desktop-*.jar 2>/dev/null | head -1 || true)
	patch_file=$(ls *.mpp 2>/dev/null | head -1 || true)
	if [[ -z "$jar_file" || -z "$patch_file" ]]; then
		red_log "[-] Missing Morphe CLI jar or *.mpp patch bundle"
		exit 1
	fi
	rm -f "$out_apk"
	local -a env_clean=(env -u CI -u GITHUB_ACTION -u GITHUB_ACTIONS -u GITHUB_ACTOR -u GITHUB_ENV -u GITHUB_EVENT_NAME -u GITHUB_EVENT_PATH -u GITHUB_HEAD_REF -u GITHUB_JOB -u GITHUB_REF -u GITHUB_REPOSITORY -u GITHUB_RUN_ID -u GITHUB_RUN_NUMBER -u GITHUB_SHA -u GITHUB_WORKFLOW -u GITHUB_WORKSPACE -u RUN_ID -u RUN_NUMBER)
	if ! eval "${env_clean[*]} java -jar \"$jar_file\" patch -p \"$patch_file\" ${excludePatches:-}${includePatches:-} --options-file \"./src/options/$2.json\" --striplibs \"$arch\" --keystore=./src/keystore/morphe.keystore --force --out=\"$out_apk\" \"$in_apk\""; then
		red_log "[-] Morphe split failed for $1 ($arch / $2)"
		rm -f "$out_apk"
		exit 1
	fi
	_verify_release_apk "$out_apk"
	unset excludePatches
	unset includePatches
}

#################################################
