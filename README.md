<div align="center">

# ⚡ Morphe Automated Builds

**Ad-free, enhanced Android APKs built automatically with [Morphe](https://github.com/MorpheApp).**

[![Automated Builds](https://img.shields.io/github/actions/workflow/status/SamuelAdmand/Morphe-automated-builds/ci.yml?branch=main&style=flat-square&logo=githubactions&logoColor=white&label=Builds)](https://github.com/SamuelAdmand/Morphe-automated-builds/actions)
[![Latest Release](https://img.shields.io/github/v/release/SamuelAdmand/Morphe-automated-builds?style=flat-square&logo=github&color=blue&label=Release)](../../releases/tag/all)
[![Android 8.0+](https://img.shields.io/badge/Android-8.0+-3DDC84?style=flat-square&logo=android&logoColor=white)](../../releases/tag/all)

**Quick Jump:** [Apps](#-apps-at-a-glance) • [Downloads](#-downloads) • [Audio Whitelist](#-audio-whitelist) • [MicroG](#-microg-setup) • [Pipeline](#️-how-it-works)

</div>

---

## 📱 Apps at a Glance

> **Tip:** Most modern Android phones need **ARM64**.  
> **YouTube** and **YouTube Music** require [MicroG RE](#-microg-setup) for Google sign-in.

| App | Version & Patch | Updated |
| :--- | :--- | :--- |
| [**YouTube**](#-youtube) | `v21.35.448` <!-- app-version:youtube --><br>`Morphe v2.6.0` <!-- patch-version:youtube --> | `2026-12-14 16:15 UTC` <!-- timestamp:youtube --> |
| [**YouTube (Whitelist)**](#-audio-whitelist) | `v21.35.448` <!-- app-version:youtube-whitelist --><br>`Morphe v2.6.0` <!-- patch-version:youtube-whitelist --> | `2026-12-14 16:15 UTC` <!-- timestamp:youtube-whitelist --> |
| [**YouTube Music**](#-youtube-music) | `v9.35.54` <!-- app-version:youtube-music --><br>`Morphe v2.6.0` <!-- patch-version:youtube-music --> | `2026-12-14 16:13 UTC` <!-- timestamp:youtube-music --> |
| [**YT Music (Whitelist)**](#-audio-whitelist) | `v9.35.54` <!-- app-version:youtube-music-whitelist --><br>`Morphe v2.6.0` <!-- patch-version:youtube-music-whitelist --> | `2026-12-14 16:13 UTC` <!-- timestamp:youtube-music-whitelist --> |
| [**Instagram**](#-instagram) | `v456.0.0.53.78` <!-- app-version:instagram --><br>`Piko v3.12.0` <!-- patch-version:instagram --> | `2026-12-14 01:16 UTC` <!-- timestamp:instagram --> |
| [**Reddit**](#-reddit) | `v2026.40.0` <!-- app-version:reddit --><br>`Morphe v2.6.0` <!-- patch-version:reddit --> | `2026-12-14 16:11 UTC` <!-- timestamp:reddit --> |
| [**Gboard**](#-gboard) | `v18.8.3.1022711984` <!-- app-version:gboard --><br>`Gboard Patches v5.1.0` <!-- patch-version:gboard --> | `2026-12-14 16:10 UTC` <!-- timestamp:gboard --> |

---

## 📥 Downloads

### 🎬 YouTube

**App:** `v21.35.448` <!-- section-app-version:youtube --> • **Patch:** `Morphe v2.6.0` <!-- section-patch-version:youtube -->  
**Updated:** `2026-12-14 16:15 UTC` <!-- section-timestamp:youtube -->

| Build | APK |
| :--- | :--- |
| **ARM64** *(Recommended)* | [📥 Download](../../releases/download/all/youtube-arm64-v8a-morphe.apk) |
| **Universal** *(All CPUs)* | [📥 Download](../../releases/download/all/youtube-morphe.apk) |
| **ARMv7** *(Older 32-bit)* | [📥 Download](../../releases/download/all/youtube-armeabi-v7a-morphe.apk) |
| **x86_64** *(ChromeOS / Emu)* | [📥 Download](../../releases/download/all/youtube-x86_64-morphe.apk) |
| **x86** *(32-bit Emulator)* | [📥 Download](../../releases/download/all/youtube-x86-morphe.apk) |

<details>
<summary><b>✨ Features & notes</b></summary>

- Ad blocking, SponsorBlock, and Return YouTube Dislike
- Background playback, swipe volume/brightness gestures, custom playback speeds, and AMOLED black theme
- Requires [**MicroG RE**](#-microg-setup) to sign in to your Google account

</details>

---

### 🎵 YouTube Music

**App:** `v9.35.54` <!-- section-app-version:youtube-music --> • **Patch:** `Morphe v2.6.0` <!-- section-patch-version:youtube-music -->  
**Updated:** `2026-12-14 16:13 UTC` <!-- section-timestamp:youtube-music -->

| Build | APK |
| :--- | :--- |
| **ARM64** *(Recommended)* | [📥 Download](../../releases/download/all/youtube-music-arm64-v8a-morphe.apk) |
| **ARMv7** *(Older 32-bit)* | [📥 Download](../../releases/download/all/youtube-music-armeabi-v7a-morphe.apk) |

<details>
<summary><b>✨ Features & notes</b></summary>

- Audio and video ads removed with screen-off background playback
- Permanent audio-only toggle, remembered repeat/shuffle states, and custom branding
- Requires [**MicroG RE**](#-microg-setup) to sign in to your Google account

</details>

---

### 🎧 Audio Whitelist

*Special cloned builds for **OnePlus, Oppo, and Realme** (OxygenOS / ColorOS / RealmeUI) devices to unlock system **Dolby Atmos**, **Dirac**, and **O-Reality** equalizers.*

**YT:** `v21.35.448` <!-- section-app-version:youtube-whitelist --> • `Morphe v2.6.0` <!-- section-patch-version:youtube-whitelist --> • `2026-12-14 16:15 UTC` <!-- section-timestamp:youtube-whitelist -->  
**YT Music:** `v9.35.54` <!-- section-app-version:youtube-music-whitelist --> • `Morphe v2.6.0` <!-- section-patch-version:youtube-music-whitelist --> • `2026-12-14 16:13 UTC` <!-- section-timestamp:youtube-music-whitelist -->

<details>
<summary><b>💡 Why do these builds exist?</b></summary>

On OnePlus, Oppo, and Realme devices, hardware audio processing (Dolby Atmos, Dirac Audio Tuner, O-Reality) only activates for apps on an internal system whitelist. Standard YouTube and YouTube Music are excluded.

These builds clone YouTube and YouTube Music under whitelisted package names so your phone's audio equalizer automatically engages during playback.

</details>

<details>
<summary><b>🎬 YouTube Whitelist APKs</b></summary>

| Package Identity | ARM64 | ARMv7 |
| :--- | :---: | :---: |
| **QQ Music**<br><sub>`com.tencent.qqmusic`</sub> | [📥](../../releases/download/all/youtube-arm64-v8a-qqmusic-morphe.apk) | [📥](../../releases/download/all/youtube-armeabi-v7a-qqmusic-morphe.apk) |
| **Kugou Lite**<br><sub>`com.kugou.android.lite`</sub> | [📥](../../releases/download/all/youtube-arm64-v8a-kugou-lite-morphe.apk) | [📥](../../releases/download/all/youtube-armeabi-v7a-kugou-lite-morphe.apk) |
| **Kugou**<br><sub>`com.kugou.android`</sub> | [📥](../../releases/download/all/youtube-arm64-v8a-kugou-morphe.apk) | [📥](../../releases/download/all/youtube-armeabi-v7a-kugou-morphe.apk) |
| **Kugou Viper**<br><sub>`com.kugou.viper`</sub> | [📥](../../releases/download/all/youtube-arm64-v8a-kugou-viper-morphe.apk) | [📥](../../releases/download/all/youtube-armeabi-v7a-kugou-viper-morphe.apk) |

</details>

<details>
<summary><b>🎵 YouTube Music Whitelist APKs</b></summary>

| Package Identity | ARM64 | ARMv7 |
| :--- | :---: | :---: |
| **QQ Music**<br><sub>`com.tencent.qqmusic`</sub> | [📥](../../releases/download/all/youtube-music-arm64-v8a-qqmusic-morphe.apk) | [📥](../../releases/download/all/youtube-music-armeabi-v7a-qqmusic-morphe.apk) |
| **Kugou Lite**<br><sub>`com.kugou.android.lite`</sub> | [📥](../../releases/download/all/youtube-music-arm64-v8a-kugou-lite-morphe.apk) | [📥](../../releases/download/all/youtube-music-armeabi-v7a-kugou-lite-morphe.apk) |
| **Kugou**<br><sub>`com.kugou.android`</sub> | [📥](../../releases/download/all/youtube-music-arm64-v8a-kugou-morphe.apk) | [📥](../../releases/download/all/youtube-music-armeabi-v7a-kugou-morphe.apk) |
| **Kugou Viper**<br><sub>`com.kugou.viper`</sub> | [📥](../../releases/download/all/youtube-music-arm64-v8a-kugou-viper-morphe.apk) | [📥](../../releases/download/all/youtube-music-armeabi-v7a-kugou-viper-morphe.apk) |

</details>

---

### 📸 Instagram

**App:** `v456.0.0.53.78` <!-- section-app-version:instagram --> • **Patch:** `Piko v3.12.0` <!-- section-patch-version:instagram -->  
**Updated:** `2026-12-14 01:16 UTC` <!-- section-timestamp:instagram -->

| Build | APK |
| :--- | :--- |
| **ARM64** *(Standalone)* | [📥 Download](../../releases/download/all/instagram-arm64-v8a-morphe.apk) |

<details>
<summary><b>✨ Features</b></summary>

- Removes feed, story, and reel ads
- Ghost Mode (view DMs and stories without read receipts)
- High-resolution media downloads and AMOLED dark mode

</details>

---

### 🤖 Reddit

**App:** `v2026.40.0` <!-- section-app-version:reddit --> • **Patch:** `Morphe v2.6.0` <!-- section-patch-version:reddit -->  
**Updated:** `2026-12-14 16:11 UTC` <!-- section-timestamp:reddit -->

| Build | APK |
| :--- | :--- |
| **ARM64** *(Recommended)* | [📥 Download](../../releases/download/all/reddit-arm64-v8a-morphe.apk) |
| **Universal** *(All CPUs)* | [📥 Download](../../releases/download/all/reddit-morphe.apk) |

<details>
<summary><b>✨ Features</b></summary>

- Hides promoted ads and sanitizes shared tracking links
- Built-in video download button and cleaner interface

</details>

---

### ⌨️ Gboard

**App:** `v18.8.3.1022711984` <!-- section-app-version:gboard --> • **Patch:** `Gboard Patches v5.1.0` <!-- section-patch-version:gboard -->  
**Updated:** `2026-12-14 16:10 UTC` <!-- section-timestamp:gboard -->

| Build | APK |
| :--- | :--- |
| **ARM64** *(Standalone)* | [📥 Download](../../releases/download/all/gboard-arm64-v8a-morphe.apk) |

<details>
<summary><b>✨ Features</b></summary>

- Web Clipboard (LAN PC-to-phone sync), long-press editing shortcuts, toolbar edit buttons, and inline calculator
- Custom theme ZIP imports, incognito toggle, and custom symbols tab
- Unlocks hidden Gboard features (AI writing tools, advanced voice typing, OCR, key shapes, flag editor)

</details>

---

## 🔑 MicroG Setup

**YouTube** and **YouTube Music** need **MicroG RE** to sign in with Google:

> [!IMPORTANT]
> 👉 **[Download MicroG RE (Latest Release)](https://github.com/MorpheApp/MicroG-RE/releases/latest)**
>
> 1. Install the MicroG RE APK.
> 2. Open MicroG settings, disable battery optimization for it, and sign in.
> 3. Open YouTube or YouTube Music — your account will sync automatically.

---

## ⚙️ How It Works

```mermaid
flowchart TD
    A["Every 30 min (GitHub Actions)"] --> B{"New upstream patch?"}
    B -->|Yes| C["Rebuild affected apps only"]
    B -->|No| D["Skip build"]
    C --> E["Verify downloaded APK / bundle"]
    E --> F["Patch & sign with Morphe CLI"]
    F --> G["Publish to rolling release 'all'"]
    G --> H["Update README metadata"]
```

- **Selective Checks:** Monitors `MorpheApp`, `crimera/piko`, and `jasonwu1994/Gboard-patches` every 30 minutes using authenticated GitHub API calls and rebuilds only outdated apps.
- **Verified Builds:** Every downloaded APK/bundle, merged split, and patched output is validated before publishing so failed builds never overwrite good releases or README timestamps.
- **Single Rolling Release:** All APKs live under [`all`](../../releases/tag/all) so direct download links stay stable.

---

## 🌟 Credits

- **[Morphe](https://github.com/MorpheApp)** — Patching engine, CLI, and core patches
- **[Piko](https://github.com/crimera/piko)** — Instagram patches
- **[Gboard Patches](https://github.com/jasonwu1994/Gboard-patches)** — Gboard patches by jasonwu1994
- **[MicroG RE](https://github.com/MorpheApp/MicroG-RE)** — Google Play Services re-implementation

<div align="center">
  <sub>Maintained by <b><a href="https://github.com/SamuelAdmand">Samuel Admand</a></b> • Built with GitHub Actions</sub>
</div>
