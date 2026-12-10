# Shared project routing for Claude Code and Codex.
_ai_is_work_dir() {
  local code_dir="${HOME:A}/code"
  local dir="${1:A}"
  [[ "$dir" == "$code_dir"/* ]] || return 1
  local relative="${dir#"$code_dir"/}"
  local project="${relative%%/*}"
  [[ "${project:l}" =~ '(^|[-_.])(drplt|droplet)([-_.]|$)' ]] && return 0
  case "$project" in
    activepieces-test|ai-spend|Cascade|hiring|integration-service|skills|skills-internal) return 0 ;;
  esac
  return 1
}

_ai_account_for_dir() {
  local common_dir
  if _ai_is_work_dir "$1"; then
    print -r -- work
  elif common_dir=$(command git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) &&
       _ai_is_work_dir "$common_dir"; then
    # Linked worktrees can live anywhere, including outside ~/code.
    print -r -- work
  elif command git -C "$1" config --local --get-regexp '^remote\..*\.url$' \
       '^(https?://([^/@]+@)?|ssh://([^/@]+@)?|git://|git@)github\.com(:[0-9]+)?[:/]drplt/[^/]+/?$' >/dev/null 2>&1; then
    # Also recognize renamed clones and forks with a Droplet upstream.
    print -r -- work
  else
    print -r -- personal
  fi
}
