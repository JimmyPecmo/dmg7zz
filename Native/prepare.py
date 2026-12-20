"""Adapt the pinned Automator action at build time. Fail on source drift."""
import pathlib, plistlib, sys, re

def adapt(src):
    def change(old, new):
        nonlocal src
        if src.count(old) != 1:
            raise ValueError("Unexpected v1.3 action near " + old)
        src = src.replace(old, new)

    change('DEST="$HOME/Applications"', 'DEST="$DMG_DEST"')
    start = src.index('extract_dmg()')
    end = src.index('rc=$?', start)
    part = src[start:end]
    cmd = part[part.index('"$SEVEN" x'):]
    prog = cmd.replace('-bso1', '-bso2').replace('-bsp0', '-bsp1')
    prog = prog.replace('> "$LOG_DIR/extraction.log" 2>&1',
                        '> "$DMG_UI/progress" 2> "$LOG_DIR/extraction.log" &')
    if '-bsp1' not in prog or not prog.rstrip().endswith('&'):
        raise ValueError("Unexpected extraction command")
    change(cmd+'rc=$?', '''printf '%s' "$extract" > "$DMG_UI/root"
    phase Extracting
    '''+prog.rstrip()+'''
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
    [[ ! -f "$DMG_UI/cancel" ]] || return 2''')
    change('fail() {', '''phase() { print -rn -- "$1" > "$DMG_UI/phase"; }
fail() {''')
    src = re.sub(r'(?m)^dialog\(\) \{.*?^}', '''dialog() {
    print -r -- "$1" "$2" >> "$DMG_UI/error"
}''', src, flags=re.S)
    for needle, label in [('inspect_metadata "$app"', 'Verifying'),
                          ('if ! /usr/bin/ditto', 'Copying'),
                          ('if ! verify_policy', 'Assessing'),
                          ('COMMITTED=1', 'Installed')]:
        change(needle, 'phase '+label+'\n    '+needle)
    change('extract_dmg "$dmg" "$extract" || return 1', 'extract_dmg "$dmg" "$extract" || return $?')
    change('process_dmg "$dmg"\n    result=$?', '''process_dmg "$dmg"
    result=$?
    echo "$result" > "$DMG_UI/result"''')
    # Finder and error presentation belong to the native queue.
    return src[:src.rindex('if (( SUCCESS > 0 )); then')] + 'exit 0\n'

def scripts(obj):
    if isinstance(obj, str) and 'recover_rejected_links()' in obj:
        yield obj
    elif isinstance(obj, (dict, list)):
        for x in obj.values() if isinstance(obj, dict) else obj:
            yield from scripts(x)

if __name__ == '__main__':
    data = plistlib.loads(pathlib.Path(sys.argv[1]).read_bytes())
    source, = set(scripts(data))
    pathlib.Path(sys.argv[2]).write_text(adapt(source))
