#!/bin/sh
set -u
# This file is the complete Codex CLI plugin. The host invokes it directly.
id=codex; name="Codex CLI"; cmd=codex; source=https://github.com/openai/codex
request=$(cat); now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
. "$(dirname "$0")/health-check.sh"
. "$(dirname "$0")/../manager-detection.sh"
mode=$(printf '%s' "$request" | tr '\n' ' ' | sed -n 's/.*"mode"[[:space:]]*:[[:space:]]*"\([^" ]*\)".*/\1/p')
resolve_command() { command_path=$(command -v "$cmd" 2>/dev/null || true); [ -n "$command_path" ] || return 1; if command -v realpath >/dev/null 2>&1; then realpath "$command_path" 2>/dev/null; elif readlink -f "$command_path" >/dev/null 2>&1; then readlink -f "$command_path"; else printf '%s\n' "$command_path"; fi; }
detect_manager() {
  real_bin=$1
  lookup_candidate=${2:-yes}
  path_bin=$(command -v "$cmd" 2>/dev/null || true)
  check_now_detect_manager "$path_bin" "$real_bin" 'codex' "$lookup_candidate"
  manager=$CHECK_NOW_MANAGER
  manager_target=$CHECK_NOW_CANDIDATE
  manager_argv=$CHECK_NOW_ARGV
  [ -n "$manager" ] && return 0
  case "$real_bin" in
    "${CODEX_HOME:-${HOME:-}/.codex}/packages/standalone/releases/"*) manager=codex-standalone; manager_argv='["sh","-c","curl -fsSL https://chatgpt.com/codex/install.sh | sh"]' ;;
  esac
  if [ -z "$manager" ] && command -v npm >/dev/null 2>&1; then
    npm_root=$(npm root -g 2>/dev/null || true)
    case "$real_bin" in "$npm_root/@openai/codex/"*) manager=npm; manager_argv='["npm","install","-g","@openai/codex@latest"]' ;; esac
  fi
  if [ -z "$manager" ] && command -v brew >/dev/null 2>&1; then
    brew_prefix=$(brew --prefix 2>/dev/null || true)
    case "$real_bin" in
      "$brew_prefix"/*)
        if brew list --cask codex >/dev/null 2>&1; then
          manager=homebrew-cask; manager_argv='["brew","upgrade","--cask","codex"]'
        elif brew list --formula codex >/dev/null 2>&1 || brew list codex >/dev/null 2>&1; then
          manager=homebrew; manager_argv='["brew","upgrade","codex"]'
        fi
        ;;
    esac
  fi
}
case "$mode" in
  metadata)
    printf '%s\n' '{"protocol":2,"id":"codex","name":"Codex CLI","description":"Checks Codex CLI installations","tool":"codex","source_url":"https://github.com/openai/codex","runtime":"shell","capabilities":["current","refresh","health"]}'
    exit 0
    ;;
  health)
    check_now_health "$id" "$cmd" CHECK_NOW_CODEX_RELEASE_URL CHECK_NOW_CODEX_TARGET "$now"
    exit 0
    ;;
  current)
    if ! command -v "$cmd" >/dev/null 2>&1; then
      printf '{"protocol":2,"id":"%s","status":"not_installed","tool":"%s","checked_at":"%s"}\n' "$id" "$name" "$now"
    else
      version=$($cmd --version 2>/dev/null | head -n 1 | sed 's/[^0-9]*\([0-9][0-9.]*\).*/\1/' || true)
      real_bin=$(resolve_command || true)
      detect_manager "$real_bin" no
      manager_field=
      [ -n "$manager" ] && [ "$manager" != ambiguous ] && manager_field=',"manager":"'"$manager"'"'
      if [ -n "$version" ]; then
        printf '{"protocol":2,"id":"%s","status":"up_to_date","tool":"%s","installation_kind":"cli"%s,"current_version":"%s","checked_at":"%s"}\n' "$id" "$name" "$manager_field" "$version" "$now"
      else
        printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","checked_at":"%s"}\n' "$id" "$name" "$now"
      fi
    fi
    exit 0
    ;;
  refresh) ;;
  *) echo 'invalid request mode' >&2; exit 2 ;;
esac
if ! command -v "$cmd" >/dev/null 2>&1; then printf '{"protocol":2,"id":"%s","status":"not_installed","tool":"%s","checked_at":"%s","explanation":"Command not found"}\n' "$id" "$name" "$now"; exit 0; fi
version=$($cmd --version 2>/dev/null | head -n 1 | sed 's/[^0-9]*\([0-9][0-9.]*\).*/\1/' || true)
real_bin=$(resolve_command || true)
detect_manager "$real_bin" yes
release_url=${CHECK_NOW_CODEX_RELEASE_URL:-https://api.github.com/repos/openai/codex/releases/latest}
target=${CHECK_NOW_CODEX_TARGET:-}
package_managed=
case "$manager" in apt|dnf|yum|pacman|apk|snap|homebrew|homebrew-cask) package_managed=yes; [ -n "$target" ] || target=$manager_target ;; esac
if [ -z "$target" ] && [ -z "$package_managed" ] && command -v curl >/dev/null 2>&1; then release=$(curl -fsSL --max-time 5 "$release_url" 2>/dev/null || true); target=$(printf '%s' "$release" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"rust-v\([0-9][0-9.]*\)".*/\1/p' | head -n 1); fi
target=${target#v}
case "$target" in ''|*[!0-9.]*|.*|*..*|*.) target= ;; esac
is_newer() { awk -v current="$1" -v target="$2" 'BEGIN { split(current,c,"."); split(target,t,"."); for (i=1; i<=3; i++) { if ((t[i]+0) > (c[i]+0)) exit 0; if ((t[i]+0) < (c[i]+0)) exit 1 } exit 1 }'; }
if [ -z "$version" ] || [ -z "$target" ]; then
  if [ "$package_managed" = yes ]; then printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","manager":"%s","checked_at":"%s","source_url":"%s","explanation":"Could not determine the package manager candidate version"}\n' "$id" "$name" "$manager" "$now" "$source"
  else printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","checked_at":"%s","source_url":"%s","explanation":"Could not determine installed or latest release version"}\n' "$id" "$name" "$now" "$source"; fi
elif is_newer "$version" "$target"; then
  case "$manager" in
    codex-standalone) printf '{"protocol":2,"id":"%s","status":"update_available","tool":"%s","installation_kind":"cli","manager":"codex-standalone","current_version":"%s","target_version":"%s","argv":["sh","-c","curl -fsSL https://chatgpt.com/codex/install.sh | sh"],"checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$version" "$target" "$now" "$source" ;;
    npm) printf '{"protocol":2,"id":"%s","status":"update_available","tool":"%s","installation_kind":"cli","manager":"npm","current_version":"%s","target_version":"%s","argv":["npm","install","-g","@openai/codex@latest"],"checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$version" "$target" "$now" "$source" ;;
    homebrew|homebrew-cask) printf '{"protocol":2,"id":"%s","status":"update_available","tool":"%s","installation_kind":"cli","manager":"homebrew","current_version":"%s","target_version":"%s","argv":%s,"checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$version" "$target" "$manager_argv" "$now" "$source" ;;
    apt|dnf|yum|pacman|apk|snap) printf '{"protocol":2,"id":"%s","status":"update_available","tool":"%s","installation_kind":"cli","manager":"%s","current_version":"%s","target_version":"%s","argv":%s,"checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$manager" "$version" "$target" "$manager_argv" "$now" "$source" ;;
    *) printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","installation_kind":"cli","current_version":"%s","target_version":"%s","checked_at":"%s","source_url":"%s","explanation":"A newer official release exists, but the installation manager is not proven"}\n' "$id" "$name" "$version" "$target" "$now" "$source" ;;
  esac
else
  manager_field=; [ -n "$manager" ] && manager_field=',"manager":"'"$manager"'"'
  printf '{"protocol":2,"id":"%s","status":"up_to_date","tool":"%s","installation_kind":"cli"%s,"current_version":"%s","checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$manager_field" "$version" "$now" "$source"
fi
