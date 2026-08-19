#!/bin/bash

# Auto setup of CardDAV contacts for Ubuntu Touch
#
# Created by Samy Tichadou (tonton) — samytichadou@gmail.com
# Cleaned up by Icefields (2026)
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

# Based on a script by Sebastian Gallehr <sebastian@gallehr.de>
# Thanks to: Sebastian Gallehr <sebastian@gallehr.de>
# Thanks to: Tiago Carrondo <tcarrondo@ubuntu.com>
# Thanks to: Romain Fluttaz <romain@botux.fr>
# Thanks to: Wayne Ward <info@wayneward.co.uk>
# Thanks to: Mitchell Reese <mitchell@curiouslegends.com.au>

# =============================================================================
# Configuration
# =============================================================================

HOME_DIR="${HOME:-/home/phablet}"
SYSTEMD_USER_DIR="$HOME_DIR/.config/systemd/user"
APPLICATIONS_DIR="$HOME_DIR/.local/share/applications"
SYNCEVOLUTION_CONFIG_DIR="$HOME_DIR/.config/syncevolution"

# =============================================================================
# Pre-flight checks
# =============================================================================

if ! command -v syncevolution &>/dev/null; then
    echo "Error: syncevolution is not installed."
    echo "Install it with: sudo apt install syncevolution"
    exit 1
fi

# =============================================================================
# Validation functions
# =============================================================================

# Validate URL: non-empty, starts with http(s)://, warn on HTTP
validate_url() {
    local url="$1"
    if [[ -z "$url" ]]; then
        echo "Error: URL cannot be empty."
        return 1
    fi
    if [[ "$url" != http://* && "$url" != https://* ]]; then
        echo "Error: URL must start with http:// or https://"
        return 1
    fi
    if [[ "$url" == http://* ]]; then
        echo "Warning: Using HTTP (unencrypted). Credentials will be sent in plaintext."
        read -p "Continue anyway? (Y/N) " confirm_http
        [[ "$confirm_http" == [yY] ]] || return 1
    fi
    return 0
}

# Validate identifier: no spaces (for config/source names used in systemd units)
validate_id() {
    local name="$1"
    local label="$2"
    if [[ -z "$name" ]]; then
        echo "Error: $label cannot be empty."
        return 1
    fi
    if [[ "$name" == *..* || "$name" == */* ]]; then
        echo "Error: $label must not contain path separators or '..'"
        return 1
    fi
    if [[ ! "$name" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
        echo "Error: $label contains invalid characters."
        echo "Allowed: letters, numbers, hyphens, underscores, dots."
        return 1
    fi
    return 0
}

# Validate display name: spaces allowed (for visual names shown to user)
validate_display_name() {
    local name="$1"
    local label="$2"
    if [[ -z "$name" ]]; then
        echo "Error: $label cannot be empty."
        return 1
    fi
    if [[ "$name" == *..* || "$name" == */* ]]; then
        echo "Error: $label must not contain path separators or '..'"
        return 1
    fi
    if [[ ! "$name" =~ ^[a-zA-Z0-9\ _.-]+$ ]]; then
        echo "Error: $label contains invalid characters."
        echo "Allowed: letters, numbers, spaces, hyphens, underscores, dots."
        return 1
    fi
    return 0
}

# =============================================================================
# Create synchronization
# =============================================================================

create_sync() {
    clear
    echo "Create Synchronization"
    echo
    echo "Enter Synchronization information"
    echo

    read -p "Enter Contacts URL: " CONTACTS_URL
    validate_url "$CONTACTS_URL" || return 1

    read -p "Enter Username: " USERNAME
    if [[ -z "$USERNAME" ]]; then
        echo "Error: Username cannot be empty."
        return 1
    fi

    read -s -p "Enter Password: " PASSWORD
    echo

    read -p "Enter Config Name: " CONTACTS_CONFIG_NAME
    validate_id "$CONTACTS_CONFIG_NAME" "Config Name" || return 1

    read -p "Enter Contacts Name: " CONTACTS_NAME
    validate_id "$CONTACTS_NAME" "Contacts Name" || return 1

    read -p "Enter Contacts Visual Name: " CONTACTS_VISUAL_NAME
    validate_display_name "$CONTACTS_VISUAL_NAME" "Contacts Visual Name" || return 1

    echo
    read -p "Create Manual Sync Icon? (Y/N) " DESKTOPFILE
    read -p "Create Automatic Systemd Sync? (Y/N) " SYSTEMD

    if [[ "$SYSTEMD" == [yY] ]]; then
        while true; do
            read -p "Automatic Systemd Sync Frequency (1-WEEKLY, 2-DAILY, 3-PRECISE): " SYSTEMDFREQTYPE
            if [[ "$SYSTEMDFREQTYPE" != [123] ]]; then
                echo "Invalid entry."
                continue
            fi
            if [[ "$SYSTEMDFREQTYPE" == 1 ]]; then
                read -p "Day for the Sync Process to start (Mon, Tue, Wed, Thu, Fri, Sat, Sun): " SYSTEMDFREQDAY
                local DAYS=("Mon" "Tue" "Wed" "Thu" "Fri" "Sat" "Sun")
                if ! [[ " ${DAYS[*]} " =~ " $SYSTEMDFREQDAY " ]]; then
                    echo "Invalid entry."
                    continue
                fi
            fi
            if [[ "$SYSTEMDFREQTYPE" == 3 ]]; then
                read -p "Sync Frequency in Hours (0-999): " SYSTEMDFREQHOUR
                if ! echo "$SYSTEMDFREQHOUR" | grep -Eq '^[0-9]+$'; then
                    echo "Invalid entry."
                    continue
                fi
                if ! (( SYSTEMDFREQHOUR >= 0 && SYSTEMDFREQHOUR <= 999 )); then
                    echo "Invalid entry."
                    continue
                fi
            else
                read -p "Hour for the Sync Process to start (0-23): " SYSTEMDFREQHOUR
                if ! echo "$SYSTEMDFREQHOUR" | grep -Eq '^[0-9]+$'; then
                    echo "Invalid entry."
                    continue
                fi
                if ! (( SYSTEMDFREQHOUR >= 0 && SYSTEMDFREQHOUR <= 23 )); then
                    echo "Invalid entry."
                    continue
                fi
            fi
            break
        done
    fi

    echo
    read -p "Process? (Y/N) " confirm
    [[ "$confirm" == [yY] ]] || return 0

    # --- Execute sync setup ---
    clear
    echo "Create Synchronization"
    echo
    echo "Creating Synchronization..."
    echo

    # Create local contact list
    if ! syncevolution --create-database backend=evolution-contacts "database=$CONTACTS_VISUAL_NAME"; then
        echo "Error: Failed to create local contact database."
        return 1
    fi

    # Create peer (remote CardDAV server)
    if ! syncevolution --configure --template webdav \
            "username=$USERNAME" "password=$PASSWORD" \
            "syncURL=$CONTACTS_URL" keyring=no \
            "target-config@$CONTACTS_CONFIG_NAME"; then
        echo "Error: Failed to create peer configuration."
        return 1
    fi

    # Create new local source
    if ! syncevolution --configure backend=evolution-contacts \
            "database=$CONTACTS_VISUAL_NAME" @default "$CONTACTS_NAME"; then
        echo "Error: Failed to create local source."
        return 1
    fi

    # Add remote database
    if ! syncevolution --configure "database=$CONTACTS_URL" backend=carddav \
            "target-config@$CONTACTS_CONFIG_NAME" "$CONTACTS_NAME"; then
        echo "Error: Failed to add remote database."
        return 1
    fi

    # Connect remote contact list with local databases
    if ! syncevolution --configure --template SyncEvolution_Client Sync=None \
            "syncURL=local://@$CONTACTS_CONFIG_NAME" \
            "$CONTACTS_CONFIG_NAME" "$CONTACTS_NAME"; then
        echo "Error: Failed to connect remote and local databases."
        return 1
    fi

    # Add local database to the source
    if ! syncevolution --configure sync=two-way backend=evolution-contacts \
            "database=$CONTACTS_VISUAL_NAME" \
            "$CONTACTS_CONFIG_NAME" "$CONTACTS_NAME"; then
        echo "Error: Failed to add local database to source."
        return 1
    fi

    # First sync (pull from remote)
    if ! syncevolution --sync refresh-from-remote "$CONTACTS_CONFIG_NAME" "$CONTACTS_NAME"; then
        echo "Error: First sync failed."
        return 1
    fi

    # Harden config file permissions (password is stored in plaintext with keyring=no)
    if [[ -d "$SYNCEVOLUTION_CONFIG_DIR" ]]; then
        find "$SYNCEVOLUTION_CONFIG_DIR" -type f -exec chmod 600 {} + 2>/dev/null
        find "$SYNCEVOLUTION_CONFIG_DIR" -type d -exec chmod 700 {} + 2>/dev/null
    fi

    echo
    echo "Synchronization of '$CONTACTS_VISUAL_NAME' created."

    # Create desktop file
    if [[ "$DESKTOPFILE" == [yY] ]]; then
        echo
        echo "Creating Desktop File..."
        mkdir -p "$APPLICATIONS_DIR"
        local desktop_filename="sync.$CONTACTS_VISUAL_NAME.tonton"
        cat > "$APPLICATIONS_DIR/$desktop_filename.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Sync $CONTACTS_VISUAL_NAME
Exec=syncevolution --sync two-way $CONTACTS_CONFIG_NAME
Terminal=false
Icon=/usr/share/icons/suru/status/scalable/syncing.svg
EOF
        echo "Desktop File Created."
    fi

    # Create systemd timer
    if [[ "$SYSTEMD" == [yY] ]]; then
        echo
        echo "Creating Sync Timer..."
        mkdir -p "$SYSTEMD_USER_DIR"
        local timer_name="sync_carddav_$CONTACTS_VISUAL_NAME"

        # Service file (no [Install] section — triggered only by timer)
        {
            echo "[Unit]"
            echo "Description=sync carddav $CONTACTS_CONFIG_NAME"
            echo ""
            echo "[Service]"
            echo "Type=oneshot"
            echo "ExecStart=syncevolution --sync two-way $CONTACTS_CONFIG_NAME"
        } > "$SYSTEMD_USER_DIR/$timer_name.service"

        # Timer file
        {
            echo "[Unit]"
            echo "Description=sync carddav $CONTACTS_CONFIG_NAME"
            echo ""
            echo "[Timer]"
            echo "OnStartupSec=0min"
            if [[ "$SYSTEMDFREQTYPE" == 3 ]]; then
                echo "OnUnitActiveSec=${SYSTEMDFREQHOUR}h"
            elif [[ "$SYSTEMDFREQTYPE" == 1 ]]; then
                echo "OnCalendar=${SYSTEMDFREQDAY} *-*-* ${SYSTEMDFREQHOUR}:00:00"
            elif [[ "$SYSTEMDFREQTYPE" == 2 ]]; then
                echo "OnCalendar=*-*-* ${SYSTEMDFREQHOUR}:00:00"
            fi
            echo "Persistent=true"
            echo ""
            echo "[Install]"
            echo "WantedBy=timers.target"
        } > "$SYSTEMD_USER_DIR/$timer_name.timer"

        echo "Systemd Timer Files Created."
        echo "Starting Systemd Services..."
        systemctl --user daemon-reload
        systemctl --user enable "$timer_name.timer"
        systemctl --user start "$timer_name.service"
        systemctl --user start "$timer_name.timer"
        echo "Systemd Services Started."
    fi

    echo
    echo "Synchronization Set."
    echo
    read -n 1 -s -r -p "Press any key to continue"
}

# =============================================================================
# Remove synchronization
# =============================================================================

remove_sync() {
    clear
    echo "Remove Synchronization"
    echo

    read -p "Enter Config Name: " CONTACTS_CONFIG_NAME
    validate_id "$CONTACTS_CONFIG_NAME" "Config Name" || return 1

    read -p "Enter Contacts Visual Name: " CONTACTS_VISUAL_NAME
    validate_display_name "$CONTACTS_VISUAL_NAME" "Contacts Visual Name" || return 1

    echo
    read -p "Process? (Y/N) " confirm
    [[ "$confirm" == [yY] ]] || return 0

    clear
    echo "Remove Synchronization"
    echo
    echo "Removing Synchronization..."

    # Remove local database
    syncevolution --remove-database backend=evolution-contacts \
            "database=$CONTACTS_VISUAL_NAME" \
        2>/dev/null || echo "Warning: Could not remove local database (it may not exist)."

    # Remove peer config
    syncevolution --remove "$CONTACTS_CONFIG_NAME" 2>/dev/null \
        || echo "Warning: Could not remove peer config (it may not exist)."

    echo
    echo "'$CONTACTS_VISUAL_NAME' synchronization removed."

    # Remove desktop file
    echo
    echo "Removing Desktop File..."
    rm -f "$APPLICATIONS_DIR/sync.$CONTACTS_VISUAL_NAME.tonton.desktop"
    echo "Desktop File Removed."

    # Remove systemd timer
    echo
    echo "Removing Sync Timer..."
    local timer_name="sync_carddav_$CONTACTS_VISUAL_NAME"
    echo "Stopping Systemd Services..."
    systemctl --user stop "$timer_name.timer" 2>/dev/null || true
    systemctl --user stop "$timer_name.service" 2>/dev/null || true
    systemctl --user disable "$timer_name.timer" 2>/dev/null || true
    echo "Systemd Services Stopped."
    echo "Removing Systemd Timer Files..."
    rm -f "$SYSTEMD_USER_DIR/$timer_name.service"
    rm -f "$SYSTEMD_USER_DIR/$timer_name.timer"
    echo "Systemd Timer Files Removed."
    echo "Reloading Systemd Services..."
    systemctl --user daemon-reload

    echo
    echo "Synchronization Removed."
    echo
    read -n 1 -s -r -p "Press any key to continue"
}

# =============================================================================
# Main menu
# =============================================================================

while true; do
    clear
    echo "Sync CardDAV contacts for Ubuntu Touch"
    echo
    echo "1 - Create Synchronization"
    echo "2 - Remove Synchronization"
    echo "3 - Quit"
    read -p "Select (1-2-3): " REPLY

    case "$REPLY" in
        1) create_sync ;;
        2) remove_sync ;;
        3) clear; exit ;;
        *) ;;
    esac
done