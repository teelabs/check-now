#!/bin/sh
set -u
id=deno
name=Deno
cmd=deno
source=https://deno.com
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
. "$(dirname "$0")/health-check.sh"
. "$(dirname "$0")/../manager-detection.sh"
request=$(cat)
mode=$(printf '%s' "$request" | tr '\n' ' ' | sed -n 's/.*"mode"[[:space:]]*:[[:space:]]*"\([^" ]*\)".*/\1/p')

case "$mode" in
  metadata)
    printf '%s\n' '{"protocol":2,"id":"deno","name":"Deno","description":"Checks Deno installations","tool":"deno","source_url":"https://deno.com","runtime":"shell","capabilities":["current","refresh","health"]}'
    exit 0
    ;;
  health)
    check_now_health "$id" "$cmd" CHECK_NOW_DENO_RELEASE_URL CHECK_NOW_DENO_TARGET "$now"
    exit 0
    ;;
  current)
    if ! command -v "$cmd" >/dev/null 2>&1; then
      printf '{"protocol":2,"id":"%s","status":"not_installed","tool":"%s","checked_at":"%s"}\n' "$id" "$name" "$now"
    else
      version=$($cmd --version 2>/dev/null | head -n 1 | sed 's/[^0-9]*\([0-9][0-9.]*\).*/\1/' || true)
      check_now_detect_for_tool "$id" "$cmd" 'deno' no
      manager_field=
      [ -n "$CHECK_NOW_MANAGER" ] && [ "$CHECK_NOW_MANAGER" != ambiguous ] && manager_field=',"manager":"'"$CHECK_NOW_MANAGER"'"'
      if [ -n "$version" ]; then
        printf '{"protocol":2,"id":"%s","status":"up_to_date","tool":"%s","installation_kind":"runtime"%s,"current_version":"%s","checked_at":"%s"}\n' "$id" "$name" "$manager_field" "$version" "$now"
      else
        printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","checked_at":"%s"}\n' "$id" "$name" "$now"
      fi
    fi
    exit 0
    ;;
  refresh) ;;
  *) echo 'invalid request mode' >&2; exit 2 ;;
esac

if ! command -v "$cmd" >/dev/null 2>&1; then
  printf '{"protocol":2,"id":"%s","status":"not_installed","tool":"%s","checked_at":"%s","explanation":"Command not found"}\n' "$id" "$name" "$now"
  exit 0
fi

version=$($cmd --version 2>/dev/null | head -n 1 | sed 's/[^0-9]*\([0-9][0-9.]*\).*/\1/' || true)
check_now_detect_for_tool "$id" "$cmd" 'deno' yes
manager=$CHECK_NOW_MANAGER
manager_argv=$CHECK_NOW_ARGV
release_url=${CHECK_NOW_DENO_RELEASE_URL:-https://api.github.com/repos/denoland/deno/releases/latest}
target=${CHECK_NOW_DENO_TARGET:-}
package_managed=
case "$manager" in
  apt|dnf|yum|pacman|apk|snap|homebrew|homebrew-cask)
    package_managed=yes
    [ -n "$target" ] || target=$CHECK_NOW_CANDIDATE
    ;;
esac
if [ -z "$target" ] && [ -z "$package_managed" ] && command -v curl >/dev/null 2>&1; then
  release=$(curl -fsSL --max-time 5 "$release_url" 2>/dev/null || true)
  target=$(printf '%s' "$release" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\([0-9][0-9.]*\)".*/\1/p' | head -n 1)
fi
target=${target#v}
case "$target" in ''|*[!0-9.]*|.*|*..*|*.) target= ;; esac
is_newer() { awk -v current="$1" -v target="$2" 'BEGIN { split(current,c,"."); split(target,t,"."); for (i=1; i<=3; i++) { if ((t[i]+0) > (c[i]+0)) exit 0; if ((t[i]+0) < (c[i]+0)) exit 1 } exit 1 }'; }

if [ -z "$version" ] || [ -z "$target" ]; then
  if [ "$package_managed" = yes ]; then
    printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","installation_kind":"runtime","manager":"%s","checked_at":"%s","source_url":"%s","explanation":"Could not determine the package manager candidate version"}\n' "$id" "$name" "$manager" "$now" "$source"
  else
    printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","checked_at":"%s","source_url":"%s","explanation":"Could not determine installed or latest release version"}\n' "$id" "$name" "$now" "$source"
  fi
elif is_newer "$version" "$target"; then
  case "$manager" in
    deno-install) printf '{"protocol":2,"id":"%s","status":"update_available","tool":"%s","installation_kind":"runtime","manager":"deno-install","current_version":"%s","target_version":"%s","argv":%s,"checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$version" "$target" "$manager_argv" "$now" "$source" ;;
    apt|dnf|yum|pacman|apk|snap|homebrew|homebrew-cask) printf '{"protocol":2,"id":"%s","status":"update_available","tool":"%s","installation_kind":"runtime","manager":"%s","current_version":"%s","target_version":"%s","argv":%s,"checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$manager" "$version" "$target" "$manager_argv" "$now" "$source" ;;
    *) printf '{"protocol":2,"id":"%s","status":"unknown","tool":"%s","installation_kind":"runtime","current_version":"%s","target_version":"%s","checked_at":"%s","source_url":"%s","explanation":"A newer official release exists; the installation manager is not proven"}\n' "$id" "$name" "$version" "$target" "$now" "$source" ;;
  esac
else
  manager_field=
  [ -n "$manager" ] && [ "$manager" != ambiguous ] && manager_field=',"manager":"'"$manager"'"'
  printf '{"protocol":2,"id":"%s","status":"up_to_date","tool":"%s","installation_kind":"runtime"%s,"current_version":"%s","checked_at":"%s","source_url":"%s"}\n' "$id" "$name" "$manager_field" "$version" "$now" "$source"
fi
