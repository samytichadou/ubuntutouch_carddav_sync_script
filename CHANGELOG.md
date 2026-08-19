# Changelog

All notable changes to this project are documented in this file.

## [Unreleased] — 2026-08-19

### Security
- **Harden syncevolution config permissions**: After creating a sync configuration, all files under `~/.config/syncevolution/` are set to `600` and directories to `700`. The original script left credentials world-readable (`644`) because `keyring=no` stores passwords in plaintext.
- **HTTPS warning**: The script now warns and asks for confirmation when an `http://` URL is entered, since credentials would be sent unencrypted.
- **Input validation**: All user inputs are now validated.
  - URLs must start with `http://` or `https://`
  - Config names and source names are restricted to `[a-zA-Z0-9_.-]` (no spaces, no path separators, no `..`)
  - Visual names allow spaces but reject path separators and `..`
  - Usernames and passwords must be non-empty
  - All inputs are quoted in every command to prevent shell injection

### Bug Fixes
- **Systemd service no longer starts on every boot**: Removed `WantedBy=default.target` from the `.service` file. The service is now triggered only by its timer, not on boot. The `[Install]` section remains only on the `.timer` file (as `WantedBy=timers.target`), which is the correct pattern for timer-triggered oneshot services.
- **Relative paths replaced with absolute**: All file operations now use `$HOME`-based absolute paths instead of relying on the current working directory being `/home/phablet/`. The original script would silently write systemd unit files to the wrong location if run from any other directory.
- **Error checking on syncevolution commands**: Each `syncevolution` command now checks its exit code. If a step fails, the script reports the error and stops instead of continuing with a broken configuration.
- **`rm -f` in removal logic**: File removal now uses `rm -f` with quoted paths, preventing errors when files don't exist and handling paths with spaces correctly.
- **Systemd disable before removal**: The timer is now disabled (`systemctl --user disable`) before its unit files are removed, preventing dangling references.
- **`syncevolution --remove` added to removal**: The original script removed the local database and desktop/timer files but never removed the syncevolution peer configuration itself. The fixed script calls `syncevolution --remove <config>` to clean up properly.

### Code Quality
- **Deprecated `egrep` replaced with `grep -E`**: `egrep` has been deprecated since grep 3.8 (2007).
- **`while [[ True ]]` replaced with `while true`**: The former works (non-empty string is truthy in `[[ ]]`) but is not idiomatic bash.
- **Nested loops replaced with functions and `case`**: The control flow is now `create_sync()`, `remove_sync()`, and a `case` statement in the main loop, instead of deeply nested `while`/`if`/`break` blocks.
- **Write-to-tmp-then-mv replaced with heredocs**: Desktop and systemd unit files are now written directly to their final locations using `cat > file << EOF`, eliminating the confusing `.txt` intermediate files.
- **Pre-flight check for syncevolution**: The script checks that `syncevolution` is installed before presenting the menu.
- **`DAYS` array match fixed**: The day validation now uses proper space-padded array matching (`" ${DAYS[*]} " =~ " $day "`) instead of the original `${DAYS[@]} =~ $day` which can produce false positives (e.g., "Sat" matching "Saturday" or "Tue" matching "Tuesday").
- **Dead code removed**: Commented-out `# echo "cool"` and `# break` at the end of the main loop.
- **Menu title updated**: Changed from "Ubuntu Touch Focal" to just "Ubuntu Touch" since the script works on both Focal (20.04) and Noble (24.04).

### README
- Complete rewrite with proper installation instructions, usage guide, field reference table, security notes, troubleshooting section, and credits.