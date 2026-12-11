#!/bin/bash
# ============================================================
#  BatchPress.command  —  v6.1
#  Terminal shortcut for BatchPress: build, release, push,
#  GitHub repo sync, and licence key generation.
#  Double-click in Finder, or run: bash BatchPress.command
# ============================================================

set -e
cd "$(dirname "$0")"

BP_VERSION="6.1"
RELEASES_REPO="stephencreate/batchpress-releases"
SOURCE_REPO="stephencreate/BatchPress"

# ── Colours ──────────────────────────────────────────────
RED='\033[0;31m'; ORANGE='\033[0;33m'; GREEN='\033[0;32m'
CYAN='\033[0;36m'; BOLD='\033[1m'; DIM='\033[2m'; RESET='\033[0m'

header() { echo -e "\n${BOLD}${ORANGE}▸ $1${RESET}"; }
ok()     { echo -e "  ${GREEN}✓${RESET} $1"; }
info()   { echo -e "  ${CYAN}→${RESET} $1"; }
warn()   { echo -e "  ${ORANGE}⚠${RESET}  $1"; }
err()    { echo -e "  ${RED}✗${RESET}  $1"; }
dim()    { echo -e "  ${DIM}$1${RESET}"; }

# ── Menu ─────────────────────────────────────────────────
clear
echo -e "${BOLD}${ORANGE}"
echo "  ┌──────────────────────────────────────┐"
echo "  │   BatchPress  v${BP_VERSION}  •  Dev Tools    │"
echo "  └──────────────────────────────────────┘${RESET}"
echo ""
echo -e "  ${BOLD}1)${RESET}  Build app + DMG"
echo -e "  ${BOLD}2)${RESET}  Build + push source to GitHub (BatchPress repo)"
echo -e "  ${BOLD}3)${RESET}  Build + release DMG to GitHub (batchpress-releases repo)"
echo -e "  ${BOLD}4)${RESET}  Push source + release DMG  ${DIM}(options 2 + 3)${RESET}"
echo -e "  ${BOLD}5)${RESET}  Generate licence key"
echo -e "  ${BOLD}6)${RESET}  View current release notes"
echo -e "  ${BOLD}7)${RESET}  Open output folder"
echo -e "  ${BOLD}q)${RESET}  Quit"
echo ""
read -rp "  Choose: " CHOICE

case "$CHOICE" in
    1) ACTION="build" ;;
    2) ACTION="source" ;;
    3) ACTION="release" ;;
    4) ACTION="full" ;;
    5) ACTION="keygen" ;;
    6) ACTION="notes" ;;
    7) ACTION="open" ;;
    q|Q) echo ""; exit 0 ;;
    *) err "Unknown option."; exit 1 ;;
esac

# ════════════════════════════════════════════════════════
# BUILD
# ════════════════════════════════════════════════════════
do_build() {
    header "Building BatchPress v${BP_VERSION}…"
    if bash build.sh; then
        ok "Build complete → BatchPress_v${BP_VERSION}.dmg"
    else
        err "Build failed. Check output above."; exit 1
    fi
}

# ════════════════════════════════════════════════════════
# PUSH SOURCE
# ════════════════════════════════════════════════════════
do_source_push() {
    header "Pushing source to GitHub (${SOURCE_REPO})…"

    # Check git is set up
    if [ ! -d ".git" ]; then
        warn "No git repo here. Initialising…"
        git init
        git remote add origin "https://github.com/${SOURCE_REPO}.git" 2>/dev/null || true
    fi

    # Stage everything except build artefacts
    git add \
        Sources/ Scripts/ Resources/ \
        build.sh BatchPress.command appcast.xml \
        README.md RELEASE_GUIDE.md \
        icon.png 2>/dev/null || true

    # Prompt for commit message
    echo ""
    read -rp "  Commit message [v${BP_VERSION} update]: " MSG
    MSG="${MSG:-v${BP_VERSION} update}"

    git commit -m "$MSG

Co-Authored-By: Claude Sonnet 4.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01WM6bKTNFC44JYP4VyNJtkG" 2>/dev/null || warn "Nothing new to commit."

    info "Pushing to ${SOURCE_REPO}…"
    git push -u origin main 2>/dev/null || git push -u origin master 2>/dev/null || {
        err "Push failed — check GitHub credentials and try:"
        dim "  gh auth login"
        exit 1
    }
    ok "Source pushed to github.com/${SOURCE_REPO}"
}

# ════════════════════════════════════════════════════════
# GITHUB RELEASE (DMG → batchpress-releases)
# ════════════════════════════════════════════════════════
do_release() {
    header "Publishing DMG release to GitHub (${RELEASES_REPO})…"

    DMG="BatchPress_v${BP_VERSION}.dmg"
    if [ ! -f "$DMG" ]; then
        warn "DMG not found — building first…"
        do_build
    fi

    TAG="v${BP_VERSION}"
    NOTES="BatchPress ${BP_VERSION} — Liquid Glass UI overhaul, new BP icon, BatchPress.command shortcut, CFBundleVersion fix."

    # Check gh CLI is available
    if ! command -v gh &>/dev/null; then
        err "GitHub CLI (gh) not installed. Install with: brew install gh"
        exit 1
    fi

    # Check auth
    if ! gh auth status &>/dev/null; then
        err "Not logged in to GitHub CLI. Run: gh auth login"
        exit 1
    fi

    # Delete existing release with same tag if it exists (re-release workflow)
    gh release delete "$TAG" --repo "$RELEASES_REPO" --yes 2>/dev/null && warn "Deleted existing $TAG release." || true
    git tag -d "$TAG" 2>/dev/null || true

    info "Creating release ${TAG} on ${RELEASES_REPO}…"
    gh release create "$TAG" "$DMG" \
        --repo "$RELEASES_REPO" \
        --title "BatchPress ${BP_VERSION}" \
        --notes "$NOTES" \
        --latest

    ok "Released → github.com/${RELEASES_REPO}/releases/tag/${TAG}"
    info "DMG URL: https://github.com/${RELEASES_REPO}/releases/download/${TAG}/BatchPress_v${BP_VERSION}.dmg"
}

# ════════════════════════════════════════════════════════
# LICENCE KEY GENERATOR
# (HMAC-SHA256, no email, matches main.swift validation)
# Key format: BP + flag byte + 9 random bytes + 4-byte MAC
# ════════════════════════════════════════════════════════
do_keygen() {
    header "BatchPress Licence Key Generator"

    BP_SECRET="BP5-SU-2025-xK9mQvLzRtWpNjYcBd"

    echo ""
    echo -e "  Key type:"
    echo -e "  ${BOLD}1)${RESET}  Standard  (Licensed)       ${DIM}0x01${RESET}"
    echo -e "  ${BOLD}2)${RESET}  Owner Key                  ${DIM}0xFF${RESET}"
    echo -e "  ${BOLD}3)${RESET}  Friend Key                 ${DIM}0xFE${RESET}"
    echo -e "  ${BOLD}4)${RESET}  Colleague Key              ${DIM}0xFD${RESET}"
    echo ""
    read -rp "  Choose type [1]: " KTYPE
    KTYPE="${KTYPE:-1}"

    case "$KTYPE" in
        1) FLAG="01" ;;
        2) FLAG="FF" ;;
        3) FLAG="FE" ;;
        4) FLAG="FD" ;;
        *) FLAG="01" ;;
    esac

    # Build 12-byte payload: 0x42 0x50 FLAG 9-random-bytes
    PREFIX="4250${FLAG}"
    RAND=$(openssl rand -hex 9)
    PAYLOAD="${PREFIX}${RAND}"

    # Compute HMAC-SHA256 of payload bytes, take first 4 bytes
    PAYLOAD_BIN=$(echo "$PAYLOAD" | xxd -r -p 2>/dev/null || printf '%b' "$(echo "$PAYLOAD" | sed 's/../\\x&/g')")
    MAC=$(printf '%s' "$BP_SECRET" | openssl dgst -sha256 -hmac "$BP_SECRET" -binary 2>/dev/null | head -c 4 | xxd -p)

    # Proper HMAC: sign the payload bytes
    PAYLOAD_FILE=$(mktemp)
    echo -n "$PAYLOAD" | xxd -r -p > "$PAYLOAD_FILE"
    MAC=$(openssl dgst -sha256 -hmac "$BP_SECRET" -binary "$PAYLOAD_FILE" 2>/dev/null | head -c 4 | xxd -p)
    rm -f "$PAYLOAD_FILE"

    RAW="${PAYLOAD}${MAC}"
    # Format as XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX
    KEY=$(echo "$RAW" | tr '[:lower:]' '[:upper:]' | sed 's/.\{4\}/&-/g' | sed 's/-$//')

    echo ""
    echo -e "  ${GREEN}${BOLD}Generated key:${RESET}"
    echo ""
    echo -e "    ${BOLD}${KEY}${RESET}"
    echo ""

    # Verify it round-trips (basic check: length = 39 with dashes, 32 hex chars)
    HEX=$(echo "$KEY" | tr -d '-')
    if [ ${#HEX} -eq 32 ]; then
        ok "Key looks valid (32 hex chars)"
    else
        warn "Key length unexpected: ${#HEX} hex chars (expected 32)"
    fi

    # Copy to clipboard if pbcopy is available
    if command -v pbcopy &>/dev/null; then
        echo -n "$KEY" | pbcopy
        ok "Copied to clipboard"
    fi

    echo ""
    dim "Note: Keys are not email-linked. Keep a record of this key."
}

# ════════════════════════════════════════════════════════
# RELEASE NOTES
# ════════════════════════════════════════════════════════
do_notes() {
    header "BatchPress v${BP_VERSION} — Release Notes"
    echo ""
    echo -e "  ${BOLD}New in v6.1:${RESET}"
    echo "  • Liquid Glass logo — frosted glass BP monogram with orange accent ring"
    echo "  • Full UI overhaul — deeper glass card depth, top-edge highlights, inner glow"
    echo "  • Cleaner header layout — icon lockup across main, licence, and watch windows"
    echo "  • File list rows — tighter design, more pronounced glass depth"
    echo "  • Format selector arrow updated to →"
    echo "  • BatchPress.command — build, release, GitHub push, licence keygen"
    echo "  • Fixed CFBundleVersion mismatch in build.sh (was 580, now 610)"
    echo ""
    echo -e "  ${BOLD}From v6.0:${RESET}"
    echo "  • EPS → PNG/JPEG transparency and colour fixes"
    echo "  • Quality slider removed for EPS/AI → PNG"
    echo "  • Overwrite detection fixed for same-filename re-exports"
    echo "  • InDesign error 30485 fix (language javascript)"
}

# ════════════════════════════════════════════════════════
# OPEN OUTPUT FOLDER
# ════════════════════════════════════════════════════════
do_open() {
    open "$(pwd)"
}

# ════════════════════════════════════════════════════════
# DISPATCH
# ════════════════════════════════════════════════════════
case "$ACTION" in
    build)   do_build ;;
    source)  do_source_push ;;
    release) do_build; do_release ;;
    full)    do_build; do_source_push; do_release ;;
    keygen)  do_keygen ;;
    notes)   do_notes ;;
    open)    do_open ;;
esac

echo ""
echo -e "${GREEN}${BOLD}Done.${RESET}"
echo ""
