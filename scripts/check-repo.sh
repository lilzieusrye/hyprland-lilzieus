#!/usr/bin/env bash
# Unified quality-gate script for hyprland-lilzieus (run locally and in GitHub Actions CI).
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# 1 = a missing tool (shellcheck, luac) is a failure instead of a warning (set in CI)
REQUIRE_TOOLS="${REQUIRE_TOOLS:-0}"
FAILS=0

pass() { printf '  [PASS] %s\n' "$1"; }
warn() { printf '  [WARN] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1" >&2; FAILS=$((FAILS + 1)); }
missing_tool() {
    if [[ "$REQUIRE_TOOLS" -eq 1 ]]; then
        fail "$1 not installed (REQUIRE_TOOLS=1)"
    else
        warn "$1 not installed locally (enforced strictly in GitHub Actions CI)"
    fi
}

echo "==> [1/10] Bash syntax check (bash -n)..."
SH_FILES=()
while IFS= read -r -d '' f; do
    SH_FILES+=("$f")
done < <(find "$REPO_ROOT" \
    -not -path "$REPO_ROOT/.git/*" \
    -type f \( -name '*.sh' -o -path "$REPO_ROOT/bin/*" \) -print0 | sort -z)

bash_bad=0
for f in "${SH_FILES[@]}"; do
    # Skip non-shell files under bin/ if any
    if head -n1 "$f" | grep -qE '^#!.*(ba)?sh'; then
        if ! bash -n "$f"; then
            fail "bash -n failed: ${f#"$REPO_ROOT"/}"
            bash_bad=1
        fi
    fi
done
[[ "$bash_bad" -eq 0 ]] && pass "bash -n passed on ${#SH_FILES[@]} shell scripts"

echo "==> [2/10] ShellCheck static analysis..."
if command -v shellcheck >/dev/null 2>&1; then
    sc_targets=()
    for f in "${SH_FILES[@]}"; do
        if head -n1 "$f" | grep -qE '^#!.*(ba)?sh'; then
            sc_targets+=("$f")
        fi
    done
    # Check installer, uninstaller, build, doctor, CI scripts strictly at warning level
    if shellcheck -S warning \
        "$REPO_ROOT/install.sh" \
        "$REPO_ROOT/uninstall.sh" \
        "$REPO_ROOT/scripts/build-binaries.sh" \
        "$REPO_ROOT/scripts/doctor.sh" \
        "$REPO_ROOT/scripts/check-repo.sh" \
        "$REPO_ROOT/tests/test-install-uninstall.sh" \
        "$REPO_ROOT/bin/hyprland-0.57.2" \
        "$REPO_ROOT/config/hypr/scripts/power-lib.sh"; then
        pass "shellcheck passed on core scripts"
    else
        fail "shellcheck reported warnings/errors on core scripts"
    fi
    # Check remaining shell scripts at error level
    if shellcheck -S error "${sc_targets[@]}"; then
        pass "shellcheck (error level) passed on all ${#sc_targets[@]} scripts"
    else
        fail "shellcheck reported errors on repo scripts"
    fi
else
    missing_tool "shellcheck"
fi

echo "==> [3/10] Python syntax check (ast.parse — no .pyc side effects)..."
py_bad=0
py_count=0
while IFS= read -r -d '' pyf; do
    py_count=$((py_count + 1))
    if ! python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], "rb").read(), filename=sys.argv[1])' "$pyf"; then
        fail "Python syntax error: ${pyf#"$REPO_ROOT"/}"
        py_bad=1
    fi
done < <(find "$REPO_ROOT" -not -path "$REPO_ROOT/.git/*" -type f -name '*.py' -print0 | sort -z)
[[ "$py_bad" -eq 0 ]] && pass "Python syntax check passed on ${py_count} files"

echo "==> [4/10] JSON validation..."
json_bad=0
json_count=0
while IFS= read -r -d '' jf; do
    # Skip matugen/theme templates containing {{ placeholders
    if [[ "$jf" == *"/templates/"* ]]; then
        continue
    fi
    json_count=$((json_count + 1))
    if ! python3 -m json.tool "$jf" >/dev/null 2>&1; then
        fail "invalid JSON: ${jf#"$REPO_ROOT"/}"
        json_bad=1
    fi
done < <(find "$REPO_ROOT" -not -path "$REPO_ROOT/.git/*" -type f -name '*.json' -print0 | sort -z)
[[ "$json_bad" -eq 0 ]] && pass "valid JSON on ${json_count} files"

echo "==> [5/10] Hardcoded /home/lilzieus path leak check..."
if grep -rnI --exclude-dir=__pycache__ "/home/lilzieus" \
    "$REPO_ROOT/install.sh" \
    "$REPO_ROOT/uninstall.sh" \
    "$REPO_ROOT/bin" \
    "$REPO_ROOT/config" \
    "$REPO_ROOT/session" \
    "$REPO_ROOT/wayland-sessions" \
    "$REPO_ROOT/scripts/build-binaries.sh" \
    "$REPO_ROOT/scripts/doctor.sh" 2>/dev/null; then
    fail "found hardcoded /home/lilzieus path in shippable files"
else
    pass "zero /home/lilzieus leaks in shippable files"
fi

echo "==> [6/10] 3-way Keybind default sync check..."
if python3 - "$REPO_ROOT" <<'PYEOF'
import re, sys
from pathlib import Path

root = Path(sys.argv[1])
kb_lua = (root / "config/hypr/keybinds.lua").read_text()
binds_lua = (root / "config/quickshell/state/binds.lua").read_text()
kb_qml = (root / "config/quickshell/SettingsPages/KeybindsPage.qml").read_text()

keys = [
    "terminal", "scratch_kitty", "scratch_editor", "launcher", "overview",
    "sidepanel", "lock", "power", "settings", "wallpapers", "colorpicker",
    "todo", "bar", "clipboard", "browser", "files", "display", "layout",
    "shot", "shot_area", "game_passthrough",
]

def parse_lua(text, pattern):
    return {m.group(1): m.group(2) for m in re.finditer(pattern, text, re.MULTILINE)}

keymap = re.search(r'^local keymap = \{\n(.*?)^\}', kb_lua, re.S | re.M).group(1)
a = parse_lua(keymap, r'^\s*(\w+)\s*=\s*"([^"]+)"')
b = parse_lua(binds_lua, r'^\s*kb_(\w+)\s*=\s*"([^"]+)"')
c = parse_lua(kb_qml, r'id:\s*"(\w+)"[^}\n]*?def:\s*"([^"]+)"')

mismatches = []
for k in keys:
    va, vb, vc = a.get(k), b.get(k), c.get(k)
    if not (va and vb and vc and va == vb == vc):
        mismatches.append(f"{k}: keybinds.lua={va!r}, state/binds.lua={vb!r}, KeybindsPage.qml={vc!r}")

if mismatches:
    print("Keybind default drift detected:", file=sys.stderr)
    for m in mismatches:
        print("  " + m, file=sys.stderr)
    sys.exit(1)
PYEOF
then
    pass "3-way keybind defaults match 100% (keybinds.lua == state/binds.lua == KeybindsPage.qml)"
else
    fail "keybind default mismatch across Lua/QML files"
fi

echo "==> [7/10] Build reproducibility pin & --locked verification..."
if bash "$REPO_ROOT/scripts/build-binaries.sh" --check-pins >/dev/null; then
    pass "all 16 upstream repos have valid 40-char commit SHAs in scripts/versions.env"
else
    fail "invalid or missing upstream commit SHA pins"
fi
if grep -q "cargo build .*--locked" "$REPO_ROOT/scripts/build-binaries.sh" \
   && ! grep -E "cargo build " "$REPO_ROOT/scripts/build-binaries.sh" | grep -vq -- "--locked"; then
    pass "all cargo builds in scripts/build-binaries.sh enforce --locked"
else
    fail "cargo build without --locked found in scripts/build-binaries.sh"
fi

echo "==> [8/10] Security invariants (Lock IPC, bt-agent, uninstall manifest)..."
if python3 - "$REPO_ROOT" <<'PYEOF'
import re, sys
from pathlib import Path

root = Path(sys.argv[1])
lock_qml = (root / "config/quickshell/Lock.qml").read_text()
m = re.search(r'IpcHandler\s*\{[^}]*target:\s*"lock"[^}]*\}', lock_qml, re.S)
if not m:
    print("Missing Lock IpcHandler", file=sys.stderr); sys.exit(1)
if re.search(r'\bfunction\s+(unlock|toggle)\s*\(', m.group(0)):
    print("Lock IpcHandler exposes unlock/toggle!", file=sys.stderr); sys.exit(1)
if "cycleUser" in lock_qml or re.search(r'\buser:\s*root\.activeUser\b', lock_qml):
    print("Lock.qml allows switching PamContext user across accounts!", file=sys.stderr); sys.exit(1)
if not re.search(r'PamContext\s*\{[^}]*\buser:\s*root\.sessionOwner\b', lock_qml, re.S):
    print("Lock.qml PamContext is not pinned to root.sessionOwner!", file=sys.stderr); sys.exit(1)
if "pam.user === root.sessionOwner" not in lock_qml:
    print("Lock.qml missing pam.user === root.sessionOwner verification!", file=sys.stderr); sys.exit(1)

bt_py = (root / "config/lilzieus/bin/bt-agent.py").read_text()
if '"Trusted"' in bt_py or "'Trusted'" in bt_py:
    print("bt-agent.py still sets Trusted automatically!", file=sys.stderr); sys.exit(1)

uninst = (root / "uninstall.sh").read_text()
if re.search(r'^\s*(source|\.)\s+["\']?\$MANIFEST', uninst, re.M):
    print("uninstall.sh still sources manifest via bash!", file=sys.stderr); sys.exit(1)
if "preserve_session_app_configs" not in uninst:
    print("uninstall.sh missing preserve_session_app_configs data-loss protection!", file=sys.stderr); sys.exit(1)

inst = (root / "install.sh").read_text()
for sig in ("ERR", "INT", "TERM"):
    if not re.search(rf"trap\s+.*?\b{sig}\b", inst):
        print(f"install.sh missing rollback trap for {sig}!", file=sys.stderr); sys.exit(1)
if "preserve_session_app_configs" not in inst:
    print("install.sh missing preserve_session_app_configs data-loss protection!", file=sys.stderr); sys.exit(1)

for name, body in (("install.sh", inst), ("uninstall.sh", uninst)):
    for line in body.splitlines():
        s = line.strip()
        if s.startswith("#") or "CURRENT_USER=" in s:
            continue
        if re.search(r'(?<!\\)\$USER\b', s):
            print(f"{name} contains unguarded $USER under set -u: {s}", file=sys.stderr); sys.exit(1)

wx_qml = (root / "config/quickshell/WeatherState.qml").read_text()
if "http://" in wx_qml:
    print("WeatherState.qml still uses plaintext http:// endpoint!", file=sys.stderr); sys.exit(1)
PYEOF
then
    pass "security invariants verified (Lock IPC, bt-agent, pure-data manifest, ERR/INT/TERM traps, HTTPS weather)"
else
    fail "security invariant check failed"
fi

echo "==> [9/10] Lua syntax & Hyprland dispatch syntax..."
LUAC="$(command -v luac5.5 || command -v luac5.4 || command -v luac || true)"
if [[ -n "$LUAC" ]]; then
    if find "$REPO_ROOT/config" -name '*.lua' -not -path '*/templates/*' -print0 | xargs -0 -n1 "$LUAC" -p; then
        pass "Lua syntax check passed"
    else
        fail "Lua syntax errors in config/"
    fi
else
    missing_tool "luac"
fi
# With a Lua config, `hyprctl dispatch` only accepts Lua (hl.dsp...). The old names fail at runtime.
if python3 - "$REPO_ROOT/config" <<'PYEOF'
import re, sys
from pathlib import Path

root = Path(sys.argv[1])
old = re.compile(r"""(?:hyprctl|hypr_ipc)\b[^\n]*?\bdispatch["',\s]+(?!hl\b)[a-z]""")
bad = 0
for d in ("hypr", "quickshell", "lilzieus/bin"):
    for f in sorted((root / d).rglob("*")):
        if not f.is_file() or f.suffix == ".pyc" or "tests" in f.parts:
            continue
        text = f.read_text(encoding="utf-8", errors="ignore")
        for m in old.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            print(f"{f.relative_to(root.parent)}:{line}: {m.group(0)}...", file=sys.stderr)
            bad = 1
sys.exit(bad)
PYEOF
then
    pass "no pre-Lua hyprctl dispatch calls"
else
    fail "pre-Lua hyprctl dispatch syntax found (use hl.dsp...)"
fi

echo "==> [10/10] Install/Uninstall/Rollback integration test suite..."
if bash "$REPO_ROOT/tests/test-install-uninstall.sh"; then
    pass "integration tests passed"
else
    fail "integration tests failed"
fi

echo ""
if [[ "$FAILS" -eq 0 ]]; then
    echo "==> ALL CHECKS PASSED!"
    exit 0
else
    echo "==> FAILED: ${FAILS} check(s) failed." >&2
    exit 1
fi
