#!/usr/bin/env bash
# Vetted - updater for Linux (WoW in Wine, Lutris, Bottles or Steam) and macOS (CrossOver,
# Whisky or Wine). The same as "Vetted Updater.cmd" on Windows.
# Keeps the Mythic+ data (Data/Keys.lua) up to date every hour (on Linux a systemd user timer, or
# cron where there is no systemd; on macOS a launchd agent), and can install new addon versions.
# Works with the bash 3.2 that macOS ships. Run it from the addon folder:
#   bash vetted-updater.sh                 the menu
#   bash vetted-updater.sh install         hourly update: data only
#   bash vetted-updater.sh installaddon    hourly update: data and addon
#   bash vetted-updater.sh update          update the data now
#   bash vetted-updater.sh addon           update the addon now
#   bash vetted-updater.sh uninstall       turn the hourly update off
#   bash vetted-updater.sh auto            what the hourly update runs
# Needs curl or wget, and unzip, bsdtar or python3 for addon updates (macOS has all it needs).
# A download is used only when it matches its published SHA-256, looks like a complete data file
# and is not older than the one you have. /reload in WoW to load it.

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
SELF="$DIR/$(basename "$0")"
REPO='sixthxz/Vetted'
DATA_URL="https://github.com/$REPO/releases/download/data/Keys.lua"
RELEASE_API="https://api.github.com/repos/$REPO/releases/latest"
# Optional overrides for testing: source.txt (data URL) and release.txt (release API URL).
[ -f "$DIR/source.txt" ] && DATA_URL="$(head -n 1 "$DIR/source.txt" | tr -d '\r')"
[ -f "$DIR/release.txt" ] && RELEASE_API="$(head -n 1 "$DIR/release.txt" | tr -d '\r')"
UNIT="${VETTED_TASK:-vetted-data-update}"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
CRON_MARK="# Vetted hourly update: $DIR"
# Present when the hourly update also installs new addon versions (same file as on Windows).
AUTO_ADDON="$DIR/auto-addon.txt"
MAC=0
[ "$(uname -s 2>/dev/null)" = Darwin ] && MAC=1
LABEL="io.github.sixthxz.$UNIT"
AGENT="${VETTED_AGENT_DIR:-$HOME/Library/LaunchAgents}/$LABEL.plist"
if [ "$MAC" = 1 ]; then
    LOG_DIR="$HOME/Library/Logs/Vetted"
else
    LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/Vetted"
fi
LOG="$LOG_DIR/update.log"
QUIET=0

log() {
    [ "$QUIET" = 1 ] || echo "$1"
    mkdir -p "$LOG_DIR" 2>/dev/null || return 0
    if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 200000 ]; then rm -f "$LOG"; fi
    echo "$(date '+%Y-%m-%d %H:%M')  $1" >> "$LOG" 2>/dev/null
}

# The package manager's install command, for messages about a missing tool.
install_hint() {
    if [ "$MAC" = 1 ]; then echo "brew install $1"
    elif command -v pacman >/dev/null 2>&1; then echo "sudo pacman -S $1"
    elif command -v apt-get >/dev/null 2>&1; then echo "sudo apt install $1"
    elif command -v dnf >/dev/null 2>&1; then echo "sudo dnf install $1"
    elif command -v zypper >/dev/null 2>&1; then echo "sudo zypper install $1"
    else echo "install the $1 package"; fi
}

# fetch URL FILE: download to FILE; nonzero on any failure.
fetch() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 2 --max-time 300 -H 'User-Agent: Vetted-Updater' -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q --tries=3 --timeout=300 --user-agent='Vetted-Updater' -O "$2" "$1"
    else
        log "Neither curl nor wget is installed. Install one of them: $(install_hint curl)"
        return 1
    fi
}

# SHA-256 of a file, lowercase hex (sha256sum on Linux, shasum on macOS).
sha256() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -d' ' -f1
    else openssl dgst -sha256 "$1" | sed 's/.*= //'; fi
}

writable() {
    local probe="$DIR/.vetted-write-test"
    ( : > "$probe" ) 2>/dev/null && rm -f "$probe"
}

# When the data was made: "updated=<seconds>" at the start of the file (0 when there is none).
data_stamp() {
    local n
    [ -f "$1" ] && n="$(head -c 4096 "$1" | grep -o 'VettedKeys={updated=[0-9]*' | head -n 1 | sed 's/.*=//')"
    echo "${n:-0}"
}

update_data() {
    local data="$DIR/Data/Keys.lua" tmp="$DIR/Data/Keys.lua.download" sum published
    mkdir -p "$DIR/Data"
    sum="$(mktemp "${TMPDIR:-/tmp}/vetted-sha-XXXXXX")" || return 1
    if ! fetch "$DATA_URL" "$tmp" || ! fetch "$DATA_URL.sha256" "$sum"; then
        rm -f "$tmp" "$sum"
        log 'Mythic+ data update failed, keeping the current file: the download did not work.'
        return 1
    fi
    published="$(cut -d' ' -f1 < "$sum" | tr -d '\r\n' | tr 'A-F' 'a-f')"; rm -f "$sum"
    if [ "$(sha256 "$tmp")" != "$published" ]; then
        rm -f "$tmp"
        log 'Mythic+ data update failed, keeping the current file: the download does not match its SHA-256 (it may be mid-update; next time).'
        return 1
    fi
    if [ "$(wc -c < "$tmp")" -lt 512000 ] || ! grep -q 'VettedKeys={updated=' "$tmp"; then
        rm -f "$tmp"
        log 'Mythic+ data update failed, keeping the current file: the download is not a complete data file.'
        return 1
    fi
    if [ -f "$data" ] && [ "$(sha256 "$tmp")" = "$(sha256 "$data")" ]; then
        rm -f "$tmp"
        [ "$QUIET" = 1 ] || log 'Mythic+ data already up to date.'
        return 0
    fi
    if [ "$(data_stamp "$tmp")" -lt "$(data_stamp "$data")" ]; then
        rm -f "$tmp"
        log 'Mythic+ data update failed, keeping the current file: the download is older than the data you have.'
        return 1
    fi
    mv -f "$tmp" "$data"
    log 'Mythic+ data updated. /reload in WoW to load it.'
}

toc_version() {
    sed -n 's/^## Version:[[:space:]]*//p' "$1" | head -n 1 | tr -d '\r[:space:]'
}

# newer A B: whether version A is newer than B (1.10.0 > 1.9.7), without sort -V.
newer() {
    local a="$1" b="$2" x y
    while [ -n "$a" ] || [ -n "$b" ]; do
        x="${a%%.*}"; y="${b%%.*}"
        case "$a" in *.*) a="${a#*.}" ;; *) a='' ;; esac
        case "$b" in *.*) b="${b#*.}" ;; *) b='' ;; esac
        x="${x//[!0-9]/}"; y="${y//[!0-9]/}"
        [ "${x:-0}" -gt "${y:-0}" ] && return 0
        [ "${x:-0}" -lt "${y:-0}" ] && return 1
    done
    return 1
}

unpack() {
    if command -v unzip >/dev/null 2>&1; then unzip -q -o "$1" -d "$2"
    elif command -v bsdtar >/dev/null 2>&1; then bsdtar -xf "$1" -C "$2"
    elif command -v ditto >/dev/null 2>&1; then ditto -x -k "$1" "$2"
    elif command -v python3 >/dev/null 2>&1; then python3 -m zipfile -e "$1" "$2"
    else
        log "Cannot unpack the addon: install unzip ($(install_hint unzip)), then try again."
        return 1
    fi
}

update_addon() {
    local current latest json url work source file rel target
    current="$(toc_version "$DIR/Vetted.toc")"
    [ "$QUIET" = 1 ] || echo "Checking for a new version (you have $current)..."
    work="$(mktemp -d "${TMPDIR:-/tmp}/vetted-update-XXXXXX")" || return 1
    json="$work/release.json"
    if ! fetch "$RELEASE_API" "$json"; then
        log 'Addon update failed: could not reach GitHub.'; rm -rf "$work"; return 1
    fi
    latest="$(grep -o '"tag_name"[[:space:]]*:[[:space:]]*"[^"]*"' "$json" | head -n 1 | sed 's/.*"v\{0,1\}\([^"]*\)"$/\1/')"
    url="$(grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*\.zip"' "$json" | head -n 1 | sed 's/.*"\(http[^"]*\)"$/\1/')"
    if [ -z "$latest" ] || [ -z "$url" ]; then
        log 'Addon update failed: the release has no version or no zip.'; rm -rf "$work"; return 1
    fi
    if ! newer "$latest" "$current"; then
        [ "$QUIET" = 1 ] || log "You already have the newest version ($current)."
        rm -rf "$work"; return 0
    fi
    [ "$QUIET" = 1 ] || echo "Downloading Vetted $latest..."
    if ! fetch "$url" "$work/addon.zip" || ! mkdir -p "$work/unpacked" || ! unpack "$work/addon.zip" "$work/unpacked"; then
        log 'Addon update failed: the download or unpacking did not work.'; rm -rf "$work"; return 1
    fi
    source="$work/unpacked/Vetted"
    if [ ! -f "$source/Vetted.toc" ]; then
        log 'Addon update failed: the download does not contain the Vetted addon.'; rm -rf "$work"; return 1
    fi
    ( cd "$source" && find . -type f ) | while IFS= read -r rel; do
        rel="${rel#./}"; file="$source/$rel"; target="$DIR/$rel"
        # The data only when the one in the zip is newer.
        if [ "$rel" = 'Data/Keys.lua' ] && [ "$(data_stamp "$file")" -le "$(data_stamp "$target")" ]; then continue; fi
        mkdir -p "$(dirname "$target")"
        # Copy beside, then rename over: a running copy of this script keeps reading the old file.
        cp -f "$file" "$target.new" && mv -f "$target.new" "$target"
    done
    chmod +x "$DIR/vetted-updater.sh" 2>/dev/null
    rm -rf "$work"
    log "Addon updated from $current to $latest. Restart WoW to load it."
}

# WoW running in Wine: addon files change only while it is closed (it reads them when it starts).
wow_running() {
    pgrep -i '^(wow|wow-64|wowt|wowb)\.exe$' >/dev/null 2>&1 && return 0
    [ "$MAC" = 1 ] || return 1
    pgrep -if '[\\/](wow|wow-64|wowt|wowb)\.exe([[:space:]]|$)' >/dev/null 2>&1 || pgrep -x 'World of Warcraft' >/dev/null 2>&1
}

# The text, safe inside the launchd plist (XML).
xml() {
    local t="$1"
    t="${t//&/&amp;}"; t="${t//</&lt;}"; t="${t//>/&gt;}"
    printf '%s' "$t"
}

agent_loaded() {
    launchctl list "$LABEL" >/dev/null 2>&1
}

have_systemd() {
    command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1
}

schedule_status() {
    if [ "$MAC" = 1 ]; then [ -f "$AGENT" ] && agent_loaded; return; fi
    if [ -f "$UNIT_DIR/$UNIT.timer" ] && have_systemd && systemctl --user is-enabled "$UNIT.timer" >/dev/null 2>&1; then return 0; fi
    command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -qF "$CRON_MARK"
}

remove_schedule() {
    if [ "$MAC" = 1 ]; then
        if agent_loaded; then
            launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || launchctl unload "$AGENT" >/dev/null 2>&1
        fi
        rm -f "$AGENT"
        return 0
    fi
    if [ -f "$UNIT_DIR/$UNIT.timer" ]; then
        have_systemd && systemctl --user disable --now "$UNIT.timer" >/dev/null 2>&1
        rm -f "$UNIT_DIR/$UNIT.timer" "$UNIT_DIR/$UNIT.service"
        have_systemd && systemctl --user daemon-reload >/dev/null 2>&1
    fi
    if command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -qF "$CRON_MARK"; then
        crontab -l 2>/dev/null | grep -vF "$CRON_MARK" | crontab -
    fi
}

# install data|both
install_schedule() {
    echo
    if ! writable; then
        echo "This folder is not writable by your user: $DIR"
        return 1
    fi
    echo 'Downloading the newest Mythic+ data...'
    if ! update_data; then
        echo
        echo 'The download did not work, so the hourly update was NOT installed.'
        echo 'Check your internet connection and try again.'
        return 1
    fi
    remove_schedule
    if [ "$MAC" = 1 ]; then
        mkdir -p "$(dirname "$AGENT")"
        cat > "$AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array><string>/bin/bash</string><string>$(xml "$SELF")</string><string>auto</string></array>
    <key>StartInterval</key><integer>3600</integer>
    <key>ProcessType</key><string>Background</string>
    <key>LowPriorityIO</key><true/>
</dict>
</plist>
EOF
        launchctl bootstrap "gui/$(id -u)" "$AGENT" >/dev/null 2>&1 || launchctl load -w "$AGENT" >/dev/null 2>&1
        agent_loaded || { echo 'Could not start the launchd agent.'; return 1; }
    elif have_systemd; then
        local exec_path="${SELF//%/%%}"
        mkdir -p "$UNIT_DIR"
        printf '[Unit]\nDescription=Vetted Mythic+ data update\n\n[Service]\nType=oneshot\nExecStart=/usr/bin/env bash "%s" auto\n' "$exec_path" > "$UNIT_DIR/$UNIT.service"
        printf '[Unit]\nDescription=Vetted hourly Mythic+ data update\n\n[Timer]\nOnCalendar=hourly\nRandomizedDelaySec=300\nPersistent=true\n\n[Install]\nWantedBy=timers.target\n' > "$UNIT_DIR/$UNIT.timer"
        systemctl --user daemon-reload && systemctl --user enable --now "$UNIT.timer" >/dev/null 2>&1 || {
            echo 'Could not start the systemd timer.'; return 1; }
    elif command -v crontab >/dev/null 2>&1; then
        local cron_path="${SELF//%/\\%}"
        { crontab -l 2>/dev/null; echo "$((RANDOM % 60)) * * * * /usr/bin/env bash \"$cron_path\" auto >/dev/null 2>&1 $CRON_MARK"; } | crontab - || {
            echo 'Could not add the cron job.'; return 1; }
    else
        echo 'Neither systemd (user timers) nor cron is available, so there is nothing to run it every hour.'
        echo 'You can still choose "Update the Mythic+ data now" whenever you like.'
        return 1
    fi
    if [ "$1" = both ]; then echo 'Hourly update with new addon versions' > "$AUTO_ADDON"; else rm -f "$AUTO_ADDON"; fi
    echo
    if [ "$1" = both ]; then
        echo 'Installed. Every hour, while you are logged in, the Mythic+ data is updated in the'
        echo 'background, and a new version of Vetted is installed when there is one.'
        echo 'New versions are only installed while WoW is closed.'
    else
        echo 'Installed. Every hour, while you are logged in, the Mythic+ data is updated in the'
        echo 'background. In WoW, /reload or log in to load the newest one.'
    fi
    echo 'To stop it, run this again and choose 5.'
}

uninstall_schedule() {
    echo
    rm -f "$AUTO_ADDON"
    if ! schedule_status; then
        echo 'The hourly update is not installed.'
        return 0
    fi
    remove_schedule
    echo 'Turned off. The data you have stays; it just no longer updates by itself.'
}

auto_run() {
    QUIET=1
    writable || { log "Cannot write to $DIR."; return 3; }
    if [ -f "$AUTO_ADDON" ] && ! wow_running; then update_addon; fi
    update_data
}

menu() {
    while true; do
        clear 2>/dev/null
        echo ' Vetted - updater'
        echo ' ================'
        echo
        if schedule_status; then
            if [ -f "$AUTO_ADDON" ]; then echo ' Hourly update: Mythic+ data and addon'; else echo ' Hourly update: Mythic+ data only'; fi
        else
            echo ' Hourly update: not installed'
        fi
        writable || echo " Note: this folder is not writable by your user: $DIR"
        echo
        echo '  1. Hourly update: Mythic+ data and addon (new versions install by themselves)'
        echo '  2. Hourly update: Mythic+ data only'
        echo '  3. Update the Mythic+ data now'
        echo '  4. Update the addon to the newest version now'
        echo '  5. Turn off the hourly update'
        echo '  6. Exit'
        echo
        read -r -p ' Choose 1-6: ' choice || exit 0
        case "$choice" in
            1) install_schedule both ;;
            2) install_schedule data ;;
            3) echo; update_data ;;
            4) echo; update_addon && update_data ;;
            5) uninstall_schedule ;;
            6) exit 0 ;;
            *) continue ;;
        esac
        echo; read -r -p ' Press Enter to continue...' _ || exit 0
    done
}

if [ ! -f "$DIR/Vetted.toc" ]; then
    echo 'This file must stay inside the Vetted addon folder:'
    echo '  .../Interface/AddOns/Vetted/'
    exit 1
fi

case "${1:-}" in
    install) install_schedule data ;;
    installaddon) install_schedule both ;;
    update) update_data ;;
    addon) update_addon && update_data ;;
    uninstall) uninstall_schedule ;;
    auto) auto_run ;;
    '') menu ;;
    *) echo "Unknown option: $1 (use install, installaddon, update, addon, uninstall or auto)"; exit 2 ;;
esac
