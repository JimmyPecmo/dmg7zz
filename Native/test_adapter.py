import os, subprocess, tempfile
from pathlib import Path
from prepare import adapt

source = """
DEST="$HOME/Applications"
fail() { return 1; }
dialog() {
    exit 9
}
extract_dmg() {
    local extract="$DMG_UI"
    "$SEVEN" x -bso1 -bsp0 > "$LOG_DIR/extraction.log" 2>&1
    rc=$?
    (( rc == 0 )) || return 1
}
process_dmg() {
    extract_dmg "$dmg" "$extract" || return 1
    return 0
    : <<END
    # inspect_metadata "$app"
    # if ! /usr/bin/ditto
    # if ! verify_policy
    COMMITTED=1
END
}
process_dmg "$dmg"
    result=$?
if (( SUCCESS > 0 )); then
    exit 9
fi
"""
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    seven = root/'7zz'
    seven.write_text('#!/bin/sh\necho "42%"\necho diagnostic >&2\nsleep 0.2\nexit "$CODE"\n')
    seven.chmod(0o700)
    for code, expected in [(0,0),(2,1),(0,2)]:
        if expected == 2:
            (root/'cancel').touch()
        (root/'result').unlink(missing_ok=True)
        subprocess.run(['zsh','-fc',adapt(source)],check=True,timeout=5,
                       env=dict(os.environ, DMG_UI=tmp, LOG_DIR=tmp, SEVEN=str(seven), CODE=str(code)))
        assert (root/'result').read_text().strip() == str(expected), (expected,(root/'result').read_text())
        if expected != 2:
            assert (root/'progress').read_text().strip() == '42%'
            assert (root/'extraction.log').read_text().strip() == 'diagnostic'
