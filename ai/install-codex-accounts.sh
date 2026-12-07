#!/usr/bin/env bash
set -euo pipefail

AI_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "${AI_DIR}/link.sh"

personal_dir="$HOME/.codex"
work_dir="$HOME/.codex-work"
CHECK_ONLY=false
if [[ "${1:-}" == --check ]]; then
  CHECK_ONLY=true
  [[ -d "$personal_dir/skills" && -d "$personal_dir/rules" && -f "$personal_dir/config.toml" ]] || exit 1
else
  mkdir -p "$personal_dir/skills" "$personal_dir/rules" "$work_dir"
  touch "$personal_dir/config.toml"
  chmod 700 "$work_dir"
fi

# Each desktop instance writes its own Computer Use helper into its base config.
# Seed work once, including when migrating the old link to the personal config.
work_config="$work_dir/config.toml"
if [[ ! -f "$work_config" || -L "$work_config" || "$work_config" -ef "$personal_dir/config.toml" ]]; then
  [[ "$CHECK_ONLY" == false ]] || exit 1
  python3 - "$personal_dir" "$work_dir" <<'PY'
from pathlib import Path
import sys
import tempfile

personal, work = map(Path, sys.argv[1:])
target = work / "config.toml"
source = target if target.is_file() else personal / "config.toml"
content = source.read_text()
for relative in ("computer-use/Codex Computer Use.app/", ".tmp/bundled-marketplaces/"):
    content = content.replace(f"{personal}/{relative}", f"{work}/{relative}")

with tempfile.NamedTemporaryFile(dir=work, delete=False) as output:
    pending = Path(output.name)
    try:
        output.write(content.encode())
        output.flush()
        pending.replace(target)
    finally:
        pending.unlink(missing_ok=True)
PY
fi

shared=(skills AGENTS.md rules hooks.json)
for name in "${shared[@]}"; do
  target="$work_dir/$name"
  [[ -e "$personal_dir/$name" ]] || continue
  link_file "$personal_dir/$name" "$target"
done
[[ "$CHECK_ONLY" == false ]] || exit 0
printf '%s\n' 'Codex account directories ready. Run codex-work login to sign in with your business seat.'
