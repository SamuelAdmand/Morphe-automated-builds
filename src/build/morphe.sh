#!/bin/bash
set -eo pipefail
# Morphe build
source ./src/build/utils.sh
# Download requirements
morphe_dl(){
	dl_gh "morphe-patches" "MorpheApp" "latest"
	dl_gh "morphe-desktop" "MorpheApp" "latest"
}
1() {
	unset version lock_version
	morphe_dl
	# Patch YouTube:
	get_patches_key "youtube-morphe"
	get_apk "com.google.android.youtube" "youtube" "apk"
	record_build_metadata "youtube" "com.google.android.youtube"
	patch "youtube" "morphe"
	# Remove unused architectures
	for i in {0..3}; do
		get_patches_key "youtube-morphe"
		split_arch "youtube" "morphe"
	done
	# Audio Whitelist Variants (OnePlus / Oppo / Realme)
	for pkg_suffix in "qqmusic" "kugou-lite" "kugou" "kugou-viper"; do
		# Arm64-v8a (archs[0])
		i=0
		get_patches_key "youtube-morphe-$pkg_suffix"
		split_arch "youtube" "$pkg_suffix-morphe"
		# Armeabi-v7a (archs[1])
		i=1
		get_patches_key "youtube-morphe-$pkg_suffix"
		split_arch "youtube" "$pkg_suffix-morphe"
	done
	unset version lock_version
}
2() {
	unset version lock_version
	morphe_dl
	# Patch Reddit:
	get_patches_key "reddit-morphe"
	get_apk "com.reddit.frontpage" "reddit" "bundle_extract"
	split_editor "reddit" "reddit"
	record_build_metadata "reddit" "com.reddit.frontpage"
	patch "reddit" "morphe"
	# Patch Arm64-v8a:
	split_editor "reddit" "reddit-arm64-v8a" "exclude" "split_config.armeabi_v7a split_config.x86_64 split_config.mdpi split_config.ldpi split_config.hdpi split_config.xhdpi split_config.xxhdpi split_config.tvdpi"
	get_patches_key "reddit-morphe"
	patch "reddit-arm64-v8a" "morphe"
	unset version lock_version
}
3() {
	unset version lock_version
	morphe_dl
	# Patch YouTube Music:
	# Arm64-v8a
	get_patches_key "youtube-music-morphe"
	get_apk "com.google.android.apps.youtube.music" "youtube-music-arm64-v8a" "apk" "arm64-v8a"
	record_build_metadata "youtube-music" "com.google.android.apps.youtube.music"
	patch "youtube-music-arm64-v8a" "morphe"
	# Audio Whitelist Variants (OnePlus / Oppo)
	for pkg_suffix in "qqmusic" "kugou-lite" "kugou" "kugou-viper"; do
		get_patches_key "youtube-music-morphe-$pkg_suffix"
		patch "youtube-music-arm64-v8a" "$pkg_suffix-morphe"
	done
	# Armeabi-v7a
	get_patches_key "youtube-music-morphe"
	get_apk "com.google.android.apps.youtube.music" "youtube-music-armeabi-v7a" "apk" "armeabi-v7a"
	patch "youtube-music-armeabi-v7a" "morphe"
	# Audio Whitelist Variants (OnePlus / Oppo)
	for pkg_suffix in "qqmusic" "kugou-lite" "kugou" "kugou-viper"; do
		get_patches_key "youtube-music-morphe-$pkg_suffix"
		patch "youtube-music-armeabi-v7a" "$pkg_suffix-morphe"
	done
	unset version lock_version
}
4() {
	unset version lock_version
	# Patch Instagram (Morphe MPP):
	dl_gh "morphe-desktop" "MorpheApp" "latest"
	dl_gh "piko" "crimera" "latest"
	get_patches_key "instagram-piko"
	get_apk "com.instagram.android" "instagram-arm64-v8a" "bundle" "arm64-v8a" "120-640dpi" "Android 9.0+"
	record_build_metadata "instagram" "com.instagram.android"
	patch "instagram-arm64-v8a" "morphe"
	unset version lock_version
}
5() {
	unset version lock_version
	# Patch Gboard (Gboard-patches):
	dl_gh "morphe-desktop" "MorpheApp" "latest"
	dl_gh "Gboard-patches" "jasonwu1994" "latest"
	get_patches_key "gboard-morphe"
	# Download Gboard bundle (.apkm), merge splits via APKEditor, and patch to standalone APK
	get_apk "com.google.android.inputmethod.latin" "gboard-arm64-v8a" "bundle" "arm64-v8a"
	record_build_metadata "gboard" "com.google.android.inputmethod.latin"
	patch "gboard-arm64-v8a" "morphe"
	unset version lock_version
}
case "$1" in
    1)
        1
        ;;
    2)
        2
        ;;
    3)
        3
        ;;
    4)
        4
        ;;
    5)
        5
        ;;
    *)
        red_log "[-] Unknown app index: ${1:-<empty>} (expected 1..5)"
        exit 1
        ;;
esac
