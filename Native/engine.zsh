
#!/bin/zsh

# ============================================================
# dmg7zz v2.0.1
# Extract. Install. Never mount.
# Revised symbolic link recovery build
# ============================================================

emulate -L zsh
setopt pipefail extendedglob
umask 077

export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
export LC_ALL=C

APP_NAME="dmg7zz"
VERSION="2.0.1"

DEST="$DMG_DEST"
LOG_ROOT="$HOME/Library/Logs/dmg7zz"

WORK=""
TRANSACTION=""
STAGE=""
BACKUP=""
FINAL=""
LOCK=""
LOG_DIR=""

LOCK_OWNED=0
COMMITTED=0

SUCCESS=0
FAILED=0
SKIPPED=0

# ============================================================
# NATIVE INTERFACE
# ============================================================

dialog() {
    print -r -- "$1" "$2" >> "$DMG_UI/error"
}

notify() {
    /usr/bin/osascript - "$1" <<'APPLESCRIPT'
on run argv
    display notification (item 1 of argv) ¬
        with title "dmg7zz"
end run
APPLESCRIPT
}

confirm_replace() {
    /usr/bin/osascript - "$1" <<'APPLESCRIPT'
on run argv
    try
        display dialog ¬
            ((item 1 of argv) & " is already installed." & ¬
            return & return & "Replace the existing application?") ¬
            with title "dmg7zz" ¬
            buttons {"Cancel", "Replace"} ¬
            default button "Cancel" ¬
            cancel button "Cancel" ¬
            with icon caution

        return "yes"

    on error number -128
        return "no"
    end try
end run
APPLESCRIPT
}

choose_application() {
    /usr/bin/osascript - "$@" <<'APPLESCRIPT'
on run argv
    set selectedApp to choose from list argv ¬
        with title "dmg7zz" ¬
        with prompt "Select the application to install:" ¬
        OK button name "Install" ¬
        cancel button name "Cancel"

    if selectedApp is false then
        return ""
    end if

    return item 1 of selectedApp
end run
APPLESCRIPT
}

# ============================================================
# LOGGING
# ============================================================

write_log() {
    local level="$1"
    local message="$2"
    local timestamp

    timestamp="$(/bin/date '+%Y-%m-%d %H:%M:%S')"

    printf '[%s] [%s] %s\n' \
        "$timestamp" "$level" "$message"

    if [[ -n "$LOG_DIR" && -d "$LOG_DIR" ]]; then

        printf '[%s] [%s] %s\n' \
            "$timestamp" "$level" "$message" \
            >> "$LOG_DIR/session.log"

    fi
}

info() {
    write_log "INFO" "$1"
}

warn() {
    write_log "WARN" "$1" >&2
}

phase() { print -rn -- "$1" > "$DMG_UI/phase"; }
fail() {
    local message="$1"

    write_log "FAIL" "$message" >&2

    if [[ -n "$LOG_DIR" ]]; then
        message="$message

Diagnostic logs:
$LOG_DIR"
    fi

    dialog "$APP_NAME" "$message" \
        >/dev/null 2>&1

    return 1
}

# ============================================================
# FILESYSTEM HELPERS
# ============================================================

path_exists() {
    [[ -e "$1" || -L "$1" ]]
}

bundle_id() {
    /usr/libexec/PlistBuddy \
        -c "Print :CFBundleIdentifier" \
        "$1/Contents/Info.plist" 2>/dev/null
}

valid_bundle() {
    local app="$1"
    local plist="$app/Contents/Info.plist"
    local executable package_type identifier

    [[ -d "$app" && ! -L "$app" ]] || return 1
    [[ -f "$plist" ]] || return 1

    /usr/bin/plutil -lint "$plist" \
        >/dev/null 2>&1 || return 1

    package_type="$(
        /usr/libexec/PlistBuddy \
            -c "Print :CFBundlePackageType" \
            "$plist" 2>/dev/null
    )" || return 1

    [[ "$package_type" == "APPL" ]] || return 1

    executable="$(
        /usr/libexec/PlistBuddy \
            -c "Print :CFBundleExecutable" \
            "$plist" 2>/dev/null
    )" || return 1

    [[ -n "$executable" ]] || return 1
    [[ "$executable" != */* ]] || return 1
    [[ "$executable" != "." ]] || return 1
    [[ "$executable" != ".." ]] || return 1

    [[ -f "$app/Contents/MacOS/$executable" ]] || return 1
    [[ -x "$app/Contents/MacOS/$executable" ]] || return 1

    identifier="$(bundle_id "$app")" || return 1

    [[ -n "$identifier" ]] || return 1

    return 0
}

# ============================================================
# CLEANUP AND ROLLBACK
# ============================================================

cleanup_current() {
    local preserve_transaction=0

    if [[ -n "$BACKUP" ]] && path_exists "$BACKUP"; then

        if (( COMMITTED )); then

            if ! /bin/rm -rf -- "$BACKUP"; then
                preserve_transaction=1
                warn "Previous application remains at $BACKUP"
            fi

        elif [[ -n "$FINAL" ]] && ! path_exists "$FINAL"; then

            info "Restoring previous installation."

            /bin/mv -n "$BACKUP" "$FINAL" \
                >/dev/null 2>&1

            if path_exists "$BACKUP"; then
                preserve_transaction=1
            fi

        else

            preserve_transaction=1

        fi

    fi

    if (( preserve_transaction )); then

        warn "Recovery directory preserved: $TRANSACTION"

        dialog "$APP_NAME — Recovery" \
            "A previous application copy has been preserved.

$BACKUP

Inspect this folder before deleting it." \
            >/dev/null 2>&1

    elif [[ -n "$TRANSACTION" && -d "$TRANSACTION" ]]; then

        /bin/rm -rf -- "$TRANSACTION" ||
            warn "Could not remove installation workspace."

    fi

    if [[ -n "$WORK" && -d "$WORK" ]]; then

        /bin/rm -rf -- "$WORK" ||
            warn "Could not remove extraction workspace."

    fi

    WORK=""
    TRANSACTION=""
    STAGE=""
    BACKUP=""
    FINAL=""

    COMMITTED=0

    return 0
}

cleanup_all() {
    cleanup_current

    if (( LOCK_OWNED )) && [[ -n "$LOCK" ]]; then
        /bin/rmdir "$LOCK" 2>/dev/null || true
        LOCK_OWNED=0
    fi
}

trap 'cleanup_all' EXIT
trap 'exit 0' INT
trap 'exit 0' TERM
trap 'exit 0' HUP

# ============================================================
# SECURITY AND INTEGRITY
# ============================================================

check_symlinks() {
    local root="${1:A}"
    local link resolved

    /usr/bin/find -P "$root" -type l -print0 \
        > "$WORK/symlinks" || return 1

    while IFS= read -r -d '' link; do

        if [[ ! -e "$link" ]]; then
            warn "Broken symbolic link: $link"
            return 1
        fi

        resolved="${link:A}"

        if [[ "$resolved" != "$root" &&
              "$resolved" != "$root/"* ]]; then

            warn "External symbolic link: $link"
            return 1

        fi

    done < "$WORK/symlinks"

    return 0
}

verify_signature() {
    local app="$1"
    local logfile="$2"

    /usr/bin/codesign \
        --verify \
        --deep \
        --strict \
        --verbose=4 \
        "$app" > "$logfile" 2>&1
}

signature_error() {
    local logfile="$1"
    local detail

    detail="$(
        /usr/bin/grep -vE \
            '^--(prepared|validated):' \
            "$logfile" |
        /usr/bin/tail -n 25
    )"

    if [[ -z "$detail" ]]; then
        detail="$(/usr/bin/tail -n 25 "$logfile")"
    fi

    printf '%s\n' "$detail"
}

verify_policy() {
    local app="$1"
    local logfile="$2"

    /usr/sbin/spctl \
        --assess \
        --type execute \
        --verbose=4 \
        "$app" > "$logfile" 2>&1
}

preserve_quarantine() {
    local source="$1"
    local target="$2"
    local quarantine attributes

    attributes="$(/usr/bin/xattr "$source" 2>/dev/null)" ||
        return 1

    if printf '%s\n' "$attributes" |
        /usr/bin/grep -Fx 'com.apple.quarantine' \
        >/dev/null; then

        quarantine="$(
            /usr/bin/xattr -px \
                com.apple.quarantine "$source" 2>/dev/null
        )" || return 1

        /usr/bin/xattr -wx \
            com.apple.quarantine \
            "$quarantine" "$target" || return 1

        info "Preserved source quarantine information."

    else

        info "Source DMG has no quarantine attribute."

    fi

    return 0
}

# ============================================================
# ARCHIVE SYMBOLIC LINK VERIFICATION
# ============================================================

verify_archive_link() {
    local relative="$1"
    local target="$2"
    local listing="$LOG_DIR/archive-list.log"
    local entry_log="$WORK/archive-link.txt"

    # Identify a unique archive entry and verify that
    # its metadata identifies it as a symbolic link.
    #
    # Accept a matching Symbolic Link property, or a
    # POSIX symbolic-link mode. When the target is not
    # in the metadata, verify the raw entry separately.

    /usr/bin/awk -v wanted="$relative" '
        BEGIN {
            RS = ""
            FS = "\n"
            count = 0
        }

        {
            found = 0

            for (i = 1; i <= NF; i++) {
                sub(/\r$/, "", $i)

                if ($i == "Path = " wanted)
                    found = 1
            }

            if (found) {
                count++
                print $0
            }
        }

        END {
            if (count != 1)
                exit 1
        }
    ' "$listing" > "$entry_log" || {

        warn "Archive entry could not be uniquely identified."
        return 1

    }

    if /usr/bin/grep -Fx \
        "Symbolic Link = $target" \
        "$entry_log" >/dev/null; then

        info "Archive symbolic link target verified."
        return 0

    fi

    # Some filesystem handlers expose the POSIX mode
    # rather than an explicit Symbolic Link property.

    if ! /usr/bin/grep -Eq \
        '^(Mode|Attributes) = .*l[rwxstST-]{9}([[:space:]]|$)' \
        "$entry_log"; then

        warn "Archive metadata does not confirm a symbolic link."
        return 1

    fi

    # Read only the exact archive entry into a temporary
    # file, not into the destination filesystem tree.

    if ! "$SEVEN" x \
        -so \
        -spd \
        -sns- \
        -bso0 \
        -bse2 \
        -bsp0 \
        "$CURRENT_DMG" \
        "$relative" \
        </dev/null \
        > "$WORK/link-target.raw" \
        2> "$LOG_DIR/link-target-read.log"; then

        warn "Could not independently read original link data."
        return 1

    fi

    if ! printf '%s' "$target" |
        /usr/bin/cmp -s - "$WORK/link-target.raw"; then

        warn "Original archive link data does not match."
        return 1

    fi

    info "Original symbolic link data verified."

    return 0
}

# ============================================================
# VALIDATED SYMBOLIC LINK RECOVERY
# ============================================================

restore_internal_link() {
    local root="${1:A}"
    local relative="$2"
    local target="$3"

    local app_root=""
    local cursor="$root"
    local parent link resolved component existing
    local placeholder_size

    local -a components target_components
    local i

    info "Checking rejected link: $relative"
    info "Original target: $target"

    # Reject ambiguous and unsafe path syntax.

    if [[ -z "$relative" || -z "$target" ||
          "$relative" == /* || "$target" == /* ||
          "$relative" == *\\* || "$target" == *\\* ||
          "$relative" == *:* || "$target" == *:* ||
          "$relative" == *[[:cntrl:]]* ||
          "$target" == *[[:cntrl:]]* ||
          "$relative" == *//* ||
          "$target" == *//* ||
          "$relative" == */ ||
          "$target" == */ ]]; then

        warn "Recovery refused: invalid path syntax."
        return 1

    fi

    components=("${(@s:/:)relative}")

    if (( ${#components[@]} < 2 )); then

        warn "Insufficient path components."
        return 1

    fi

    # Walk real parent directories without following links.

    for (( i=1; i<${#components[@]}; i++ )); do

        component="${components[i]}"

        if [[ -z "$component" ||
              "$component" == "." ||
              "$component" == ".." ]]; then

            warn "Invalid parent component."
            return 1

        fi

        cursor="$cursor/$component"

        if [[ -L "$cursor" || ! -d "$cursor" ]]; then

            warn "Missing or unsafe parent: $cursor"
            return 1

        fi

        if [[ -z "$app_root" &&
              "${component:l}" == *.app ]]; then

            app_root="$cursor"

        fi

    done

    if [[ -z "$app_root" ]]; then

        warn "Link is outside an application bundle."
        return 1

    fi

    parent="$cursor"
    component="${components[-1]}"

    if [[ -z "$component" ||
          "$component" == "." ||
          "$component" == ".." ]]; then

        warn "Invalid link filename."
        return 1

    fi

    link="$parent/$component"

    # Resolve the target without allowing traversal
    # outside the application bundle.

    cursor="$parent"
    target_components=("${(@s:/:)target}")

    for component in "${target_components[@]}"; do

        case "$component" in

            ""|".")
                continue
                ;;

            "..")

                if [[ "$cursor" == "$app_root" ]]; then

                    warn "Target escapes application bundle."
                    return 1

                fi

                cursor="${cursor:h}"
                ;;

            *)

                if [[ ! -d "$cursor" || -L "$cursor" ]]; then

                    warn "Unsafe target parent: $cursor"
                    return 1

                fi

                cursor="$cursor/$component"

                if [[ -L "$cursor" ]]; then

                    warn "Target traverses an existing symlink."
                    return 1

                fi

                if [[ ! -e "$cursor" ]]; then

                    warn "Target does not exist: $cursor"
                    return 1

                fi

                ;;

        esac

        if [[ "$cursor" != "$app_root" &&
              "$cursor" != "$app_root/"* ]]; then

            warn "Target escapes application bundle."
            return 1

        fi

    done

    resolved="${cursor:A}"

    if [[ ! -e "$resolved" ||
          ( "$resolved" != "$app_root" &&
            "$resolved" != "$app_root/"* ) ]]; then

        warn "Target resolution failed."
        return 1

    fi

    # Accept existing correct links.

    if [[ -L "$link" ]]; then

        existing="$(/usr/bin/readlink "$link")" ||
            return 1

        if [[ "$existing" == "$target" &&
              -e "$link" &&
              "${link:A}" == "$resolved" ]]; then

            info "Link already exists and is correct."
            return 0

        fi

        warn "Conflicting symbolic link: $link"
        return 1

    fi

    # Verify archive provenance before reconstructing
    # missing links or changing placeholder files.

    if ! verify_archive_link "$relative" "$target"; then

        warn "Could not verify original archive link."
        return 1

    fi

    if [[ -f "$link" ]]; then

        placeholder_size="$(
            /usr/bin/stat -f '%z' "$link"
        )" || return 1

        info "Existing placeholder size: $placeholder_size bytes"

        # Accept only an empty placeholder or a file
        # containing the exact verified target text.

        if [[ ! -s "$link" ]]; then

            info "Verified empty symbolic link placeholder."

        elif printf '%s' "$target" |
            /usr/bin/cmp -s - "$link"; then

            info "Verified text symbolic link placeholder."

        else

            warn "Existing file has unexpected contents."
            return 1

        fi

        if ! /bin/rm -- "$link"; then

            warn "Could not remove verified placeholder."
            return 1

        fi

    elif path_exists "$link"; then

        warn "Unexpected filesystem object: $link"
        return 1

    fi

    # Reconstruct the verified relative link.

    if ! /bin/ln -s -- "$target" "$link"; then

        warn "Could not create symbolic link."
        return 1

    fi

    if [[ ! -L "$link" ||
          ! -e "$link" ||
          "${link:A}" != "$resolved" ]]; then

        warn "Reconstructed link failed validation."
        /bin/rm -f -- "$link"
        return 1

    fi

    info "Successfully recovered: $relative"

    printf '%s -> %s\n' \
        "$relative" "$target" \
        >> "$LOG_DIR/recovered-links.log"

    return 0
}

recover_rejected_links() {
    local extract="$1"
    local logfile="$2"

    local prefix="ERROR: Dangerous link path was ignored : "
    local separator=" : "

    local line payload relative target
    local rejected=0
    local recovered=0
    local reported=-1
    local i

    local -a rejected_paths rejected_targets

    rejected_paths=()
    rejected_targets=()

    info "Starting validated symbolic link recovery."

    while IFS= read -r line || [[ -n "$line" ]]; do

        line="${line%$'\r'}"

        case "$line" in

            "$prefix"*)

                payload="${line#"$prefix"}"

                if [[ "$payload" != *"$separator"* ]]; then

                    warn "Cannot parse rejected link entry."
                    return 1

                fi

                relative="${payload%%"$separator"*}"
                target="${payload#*"$separator"}"

                if [[ -z "$relative" ||
                      -z "$target" ||
                      "$target" == *"$separator"* ]]; then

                    warn "Ambiguous rejected link entry."
                    return 1

                fi

                rejected_paths+=("$relative")
                rejected_targets+=("$target")

                (( rejected += 1 ))
                ;;

            "Sub items Errors: "*)

                payload="${line#Sub items Errors: }"

                if [[ "$payload" != <-> ]]; then

                    warn "Invalid extraction error count."
                    return 1

                fi

                if (( reported >= 0 &&
                      reported != payload )); then

                    warn "Inconsistent extraction error counts."
                    return 1

                fi

                reported=$payload
                ;;

            *"ERROR:"*|*"Error:"*|*"WARNING:"*|*"Warning:"*)

                warn "Unrelated extraction error: $line"
                return 1
                ;;

        esac

    done < "$logfile"

    info "Rejected symbolic links: $rejected"
    info "Reported sub-item errors: $reported"

    if (( rejected == 0 || reported != rejected )); then

        warn "Extraction errors cannot be attributed solely to rejected links."
        return 1

    fi

    for (( i=1; i<=rejected; i++ )); do

        relative="${rejected_paths[i]}"
        target="${rejected_targets[i]}"

        if ! restore_internal_link \
            "$extract" "$relative" "$target"; then

            warn "Recovery failed for: $relative"
            return 1

        fi

        (( recovered += 1 ))

    done

    info "Successfully recovered $recovered of $rejected links."

    (( recovered == rejected ))
}

# ============================================================
# EXTRACTION
# ============================================================

extract_dmg() {
    local dmg="$1"
    local extract="$2"
    local rc detail

    info "Reading disk image structure."

    if ! "$SEVEN" l -slt "$dmg" \
        > "$LOG_DIR/archive-list.log" 2>&1; then

        fail "7zz could not read this disk image."
        return 1

    fi

    info "Extracting with alternate streams disabled."

    printf '%s' "$extract" > "$DMG_UI/root"
    phase Extracting
    "$SEVEN" x \
        "-o$extract" \
        -y \
        -sns- \
        -bso2 \
        -bse2 \
        -bsp1 \
        "$dmg" \
        </dev/null \
        > "$DMG_UI/progress" 2> "$LOG_DIR/extraction.log" &
    local child=$!
    while kill -0 "$child" 2>/dev/null; do
        if [[ -f "$DMG_UI/cancel" ]]; then
            kill -TERM "$child" 2>/dev/null
            break
        fi
        sleep 0.15
    done
    wait "$child"
    rc=$?
    phase Checking
    [[ ! -f "$DMG_UI/cancel" ]] || return 2

    case "$rc" in

        0)

            info "Extraction completed successfully."
            return 0
            ;;

        2)

            warn "7zz reported extraction errors."

            if recover_rejected_links \
                "$extract" \
                "$LOG_DIR/extraction.log"; then

                info "Extraction completed with validated link recovery."
                return 0

            fi
            ;;

        *)

            warn "7zz returned exit code $rc."
            ;;

    esac

    detail="$(
        /usr/bin/grep -F '[WARN]' \
            "$LOG_DIR/session.log" |
        /usr/bin/tail -n 5
    )"

    fail "7zz extraction failed (exit code $rc).

$detail

Nothing has been installed.

See extraction.log for the complete 7zz output."

    return 1
}

# ============================================================
# METADATA DIAGNOSTICS
# ============================================================

inspect_metadata() {
    local app="$1"

    /usr/bin/find -P "$app" \
        -type f \
        \( \
            -name '._*' \
            -o \
            -name '*:com.apple.*' \
        \) \
        -print \
        > "$LOG_DIR/metadata-artifacts.log" 2>&1

    if [[ -s "$LOG_DIR/metadata-artifacts.log" ]]; then

        warn "Potential metadata artifacts remain in the bundle."

    else

        info "No matching metadata artifacts detected."

    fi

    return 0
}

# ============================================================
# PROCESS ONE DMG
# ============================================================

process_dmg() {
    local dmg="$1"
    local extract

    local app=""
    local appname candidate selected
    local answer detail old_id new_id
    local replacement_approved=0

    local -a apps

    LOG_DIR="$(
        /usr/bin/mktemp -d \
            "$LOG_ROOT/run.XXXXXXXX"
    )" || {

        fail "Could not create diagnostic log directory."
        return 1

    }

    dmg="${dmg:a}"

    CURRENT_DMG="$dmg"

    info "dmg7zz version $VERSION"
    info "Build: revised symbolic link recovery"
    info "Source: $dmg"
    info "Destination: $DEST"
    info "Bundled executable: $SEVEN"

    /usr/bin/sw_vers \
        > "$LOG_DIR/system.log" 2>&1

    /usr/bin/uname -m \
        >> "$LOG_DIR/system.log" 2>&1

    "$SEVEN" -h \
        > "$LOG_DIR/7zz-version.log" 2>&1

    # Validate input.

    if [[ "${dmg:l}" != *.dmg ]]; then

        fail "Only .dmg files are supported."
        return 1

    fi

    if [[ ! -f "$dmg" || ! -r "$dmg" ]]; then

        fail "Cannot read the selected disk image:

$dmg"

        return 1

    fi

    notify "Extracting ${dmg:t}..." \
        >/dev/null 2>&1 || true

    # Create private temporary workspace.

    WORK="$(
        /usr/bin/mktemp -d \
            "${TMPDIR:-/tmp}/dmg7zz.XXXXXXXX"
    )" || {

        fail "Could not create temporary workspace."
        return 1

    }

    WORK="${WORK:A}"
    extract="$WORK/extract"

    /bin/mkdir "$extract" || {

        fail "Could not create extraction directory."
        return 1

    }

    # Extract DMG.

    extract_dmg "$dmg" "$extract" || return $?

    # Locate application bundles.

    info "Locating macOS application bundles."

    /usr/bin/find -P "$extract" \
        -type d \
        -iname '*.app' \
        -prune \
        -print0 > "$WORK/apps" || {

            fail "Could not inspect extracted contents."
            return 1

        }

    apps=()

    while IFS= read -r -d '' candidate; do

        if check_symlinks "$candidate" &&
           valid_bundle "$candidate"; then

            apps+=("$candidate")
            info "Application candidate: $candidate"

        else

            warn "Invalid application candidate: $candidate"

        fi

    done < "$WORK/apps"

    if (( ${#apps[@]} == 0 )); then

        fail "No valid macOS application bundle was found.

The disk image may use an unsupported filesystem or installer layout."

        return 1

    fi

    # Select application.

    if (( ${#apps[@]} > 1 )); then

        selected="$(choose_application "${apps[@]}")" || {

            fail "Application selection failed."
            return 1

        }

        [[ -n "$selected" ]] || return 2

        for candidate in "${apps[@]}"; do

            if [[ "$candidate" == "$selected" ]]; then

                app="$candidate"
                break

            fi

        done

        if [[ -z "$app" ]]; then

            fail "Invalid application selection."
            return 1

        fi

    else

        app="${apps[1]}"

    fi

    appname="${app:t}"

    info "Selected application: $appname"

    phase Verifying
    inspect_metadata "$app"

    # Verify symbolic links.

    if ! check_symlinks "$app"; then

        fail "$appname contains broken or unsafe symbolic links."
        return 1

    fi

    # Verify original developer signature.

    info "Verifying original developer signature."

    if ! verify_signature \
        "$app" \
        "$LOG_DIR/signature-original.log"; then

        detail="$(
            signature_error "$LOG_DIR/signature-original.log"
        )"

        fail "Code signature verification failed for $appname.

$detail

Nothing has been installed."

        return 1

    fi

    info "Original developer signature is valid."

    # Check installation destination.

    FINAL="$DEST/$appname"

    if [[ "${FINAL:A}" == "$APP_ROOT" ]]; then

        fail "dmg7zz cannot replace itself while running."
        return 1

    fi

    if path_exists "$FINAL"; then

        if [[ -L "$FINAL" || ! -d "$FINAL" ]]; then

            fail "The destination is not a regular application directory:

$FINAL"

            return 1

        fi

        old_id="$(bundle_id "$FINAL")"
        new_id="$(bundle_id "$app")"

        if [[ -z "$old_id" || "$old_id" != "$new_id" ]]; then

            fail "An unrelated application already uses the name $appname.

The existing application was not changed."

            return 1

        fi

        answer="$(confirm_replace "$appname")" || {

            fail "Could not display replacement confirmation."
            return 1

        }

        if [[ "$answer" != "yes" ]]; then

            info "Replacement cancelled."
            return 2

        fi

        replacement_approved=1

    fi

    # Prepare installation transaction.

    TRANSACTION="$(
        /usr/bin/mktemp -d \
            "$DEST/.dmg7zz.XXXXXXXX"
    )" || {

        fail "Could not create installation workspace."
        return 1

    }

    /bin/mkdir \
        "$TRANSACTION/staged" \
        "$TRANSACTION/backup" || {

            fail "Could not prepare installation workspace."
            return 1

        }

    STAGE="$TRANSACTION/staged/$appname"
    BACKUP="$TRANSACTION/backup/$appname"

    # Copy application.

    info "Copying application into staging directory."

    notify "Verifying and installing $appname..." \
        >/dev/null 2>&1 || true

    phase Copying
    if ! /usr/bin/ditto \
        "$app" "$STAGE" \
        > "$LOG_DIR/ditto.log" 2>&1; then

        fail "Could not copy $appname.

$(/usr/bin/tail -n 15 "$LOG_DIR/ditto.log")"

        return 1

    fi

    # Preserve download quarantine.

    if ! preserve_quarantine "$dmg" "$STAGE"; then

        fail "Could not preserve download security metadata."
        return 1

    fi

    # Verify staged application.

    info "Performing staged integrity verification."

    if ! check_symlinks "$STAGE"; then

        fail "Staged application contains unsafe or broken symbolic links."
        return 1

    fi

    if ! valid_bundle "$STAGE"; then

        fail "Staged application bundle is invalid."
        return 1

    fi

    if ! verify_signature \
        "$STAGE" \
        "$LOG_DIR/signature-staged.log"; then

        detail="$(
            signature_error "$LOG_DIR/signature-staged.log"
        )"

        fail "The application failed signature verification after copying.

$detail

The existing installation was not changed."

        return 1

    fi

    info "Application signature survived copying."

    # Gatekeeper execution assessment.

    info "Performing Gatekeeper execution assessment."

    phase Assessing
    if ! verify_policy \
        "$STAGE" \
        "$LOG_DIR/security-policy.log"; then

        fail "macOS execution assessment rejected $appname.

$(/usr/bin/tail -n 20 "$LOG_DIR/security-policy.log")

Nothing has been installed."

        return 1

    fi

    info "macOS execution assessment passed."

    # Back up existing installation.

    if path_exists "$FINAL"; then

        if (( ! replacement_approved )); then

            fail "An application appeared at the destination unexpectedly.

No existing application was replaced."

            return 1

        fi

        if [[ -L "$FINAL" || ! -d "$FINAL" ]]; then

            fail "The installation destination changed unexpectedly."
            return 1

        fi

        old_id="$(bundle_id "$FINAL")"
        new_id="$(bundle_id "$STAGE")"

        if [[ -z "$old_id" || "$old_id" != "$new_id" ]]; then

            fail "The existing application changed unexpectedly."
            return 1

        fi

        info "Backing up existing application."

        if ! /bin/mv -n "$FINAL" "$BACKUP" ||
           path_exists "$FINAL" ||
           ! path_exists "$BACKUP"; then

            fail "Could not safely back up the existing application."
            return 1

        fi

    fi

    # Promote staged application.

    info "Installing application."

    if path_exists "$FINAL"; then

        fail "Installation destination already exists."
        return 1

    fi

    if ! /bin/mv -n "$STAGE" "$FINAL" ||
       path_exists "$STAGE" ||
       ! path_exists "$FINAL"; then

        fail "Could not complete installation."
        return 1

    fi

    phase Installed
    COMMITTED=1

    info "Installed successfully: $FINAL"

    notify "$appname installed successfully." \
        >/dev/null 2>&1 || true

    return 0
}

# ============================================================
# APPLICATION ENTRY POINT
# ============================================================

(( $# == 0 )) && exit 0

APP_ROOT="${1:A}"
shift

(( $# == 0 )) && exit 0

SEVEN="$APP_ROOT/Contents/Resources/7zz"

if [[ ! -f "$SEVEN" ||
      ! -x "$SEVEN" ||
      -L "$SEVEN" ]]; then

    fail "The bundled 7zz executable is missing or not executable.

Expected location:

$SEVEN"

    exit 0

fi

if ! "$SEVEN" -h >/dev/null 2>&1; then

    fail "The bundled 7zz executable could not run.

Check its architecture and macOS compatibility."

    exit 0

fi

# Prepare application and log directories.

if ! /bin/mkdir -p "$DEST" "$LOG_ROOT"; then

    fail "Could not create application or diagnostic directories."
    exit 0

fi

if [[ ! -d "$DEST" || -L "$DEST" ]]; then

    fail "The Applications destination must be a regular directory."
    exit 0

fi

if [[ ! -d "$LOG_ROOT" || -L "$LOG_ROOT" ]]; then

    fail "The diagnostic log destination is invalid."
    exit 0

fi

DEST="${DEST:A}"
LOG_ROOT="${LOG_ROOT:A}"

# Prevent simultaneous installations.

LOCK="$DEST/.dmg7zz.lock"

if ! /bin/mkdir "$LOCK" 2>/dev/null; then

    fail "Another dmg7zz installation may be running.

If no installation is running, inspect:

$LOCK"

    exit 0

fi

LOCK_OWNED=1

# ============================================================
# PROCESS SELECTED DISK IMAGES
# ============================================================

TOTAL=$#

for dmg in "$@"; do

    LOG_DIR=""

    process_dmg "$dmg"
    result=$?
    echo "$result" > "$DMG_UI/result"

    case "$result" in

        0)
            (( SUCCESS += 1 ))
            ;;

        2)
            (( SKIPPED += 1 ))
            ;;

        *)
            (( FAILED += 1 ))
            ;;

    esac

    cleanup_current

done

# ============================================================
# FINAL SUMMARY
# ============================================================

# Only display statistics for multiple DMGs.

if (( TOTAL > 1 )); then

    dialog "$APP_NAME — Complete" \
        "Installed: $SUCCESS
Failed: $FAILED
Skipped: $SKIPPED

Diagnostic logs:
$LOG_ROOT" >/dev/null 2>&1

fi

# Open Applications exactly once.

exit 0
