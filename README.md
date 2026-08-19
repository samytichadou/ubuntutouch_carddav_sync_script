# Ubuntu Touch CardDAV Sync Script

A bash script to set up **CardDAV contact synchronization** on Ubuntu Touch using [`syncevolution`](https://syncevolution.org/).

It creates a local contact database, connects it to your remote CardDAV server (Nextcloud, Baikal, Radicale, DAViCal, etc.), and optionally sets up:

- A **desktop shortcut** for manual syncs
- A **systemd user timer** for automatic periodic syncs (hourly, daily, or weekly)

## Requirements

- Ubuntu Touch device (Focal 20.04 or Noble 24.04)
- `syncevolution` installed (`sudo apt install syncevolution`)
- Terminal access (locally or via `adb shell`)

## Installation

1. **Get the script onto your phone:**

   Via USB file transfer, or via adb:
   ```bash
   adb push carddav_config.sh /home/phablet/
   ```

2. **Make it executable:**
   ```bash
   chmod +x carddav_config.sh
   ```

3. **Run it:**
   ```bash
   ./carddav_config.sh
   ```

   If running via adb, connect to the phone shell first:
   ```bash
   adb shell
   cd /home/phablet
   ./carddav_config.sh
   ```

## Usage

The script presents a menu with three options:

### 1 — Create Synchronization

You'll be prompted for:

| Field | Description | Example |
|---|---|---|
| Contacts URL | Full CardDAV URL to your addressbook | `https://cloud.example.com/remote.php/dav/addressbooks/users/luci/contacts` |
| Username | Your account username | `luci` |
| Password | Your account password (hidden input) | `••••••••` |
| Config Name | Internal identifier (no spaces) | `mycloud` |
| Contacts Name | Internal source identifier (no spaces) | `mycontacts` |
| Contacts Visual Name | Display name shown in the contacts app | `My Cloud Contacts` |

Then choose whether to create:
- A **manual sync icon** (appears in your app drawer)
- An **automatic systemd timer** (weekly, daily, or every N hours)

The script performs an initial pull (`refresh-from-remote`) to import existing contacts.

### 2 — Remove Synchronization

Enter the Config Name and Visual Name used during setup. The script removes:
- The syncevolution configuration
- The local contact database
- The desktop shortcut (if created)
- The systemd timer and service (if created)

### 3 — Quit

Exits the script.

## Security Notes

- **Credentials are stored in plaintext** in `~/.config/syncevolution/` because `keyring=no` is used (Ubuntu Touch's keyring integration with syncevolution is unreliable). The script hardens permissions by setting config files to `600` and directories to `700` after setup.
- **Always use HTTPS URLs** — the script warns if you enter an `http://` URL since credentials would be sent unencrypted.
- Input validation prevents path traversal and shell injection in config/source names.

## How It Works

The script uses `syncevolution` with the `webdav` template to create a peer configuration pointing to your CardDAV server, then creates a local `evolution-contacts` database and links them via a `SyncEvolution_Client` template with `local://` sync URL. This is the standard pattern for CardDAV sync on Ubuntu Touch.

The systemd timer runs `syncevolution --sync two-way <config_name>` on the schedule you choose. `Persistent=true` ensures missed runs are executed after the device wakes.

## Troubleshooting

- **Sync fails:** Verify your CardDAV URL is correct and accessible from a browser. Some servers require a trailing slash.
- **Certificate errors:** If using a self-signed certificate, you may need to add it to the system trust store.
- **Contacts not appearing:** Try running `syncevolution --sync refresh-from-remote <config> <source>` manually to force a full re-pull.
- **Timer not firing:** Check with `systemctl --user list-timers` and `journalctl --user -u sync_carddav_<name>.service`.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

## Credits

- **Samy Tichadou (tonton)** — original script
- **Sebastian Gallehr** — original script it was based on
- **Tiago Carrondo, Romain Fluttaz, Wayne Ward, Mitchell Reese** — contributions
- **Icefields** — cleanup, security hardening, and rewrite (2026)