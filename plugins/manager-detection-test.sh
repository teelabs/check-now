#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

cat >"$tmp/manager" <<'EOF'
#!/bin/sh
tool=${0##*/}
last=
for arg do last=$arg; done
case "$tool:$FAKE_MANAGER" in
  dpkg-query:apt|dpkg-query:ambiguous)
    [ "$last" = "$FAKE_OWNER_PATH" ] && printf '%s: %s\n' "$FAKE_OWNER_NAME" "$last" || exit 1
    ;;
  rpm:dnf|rpm:ambiguous)
    [ "$last" = "$FAKE_OWNER_PATH" ] && printf '%s\n' "$FAKE_OWNER_NAME" || exit 1
    ;;
  pacman:pacman)
    case " $* " in *' -Qqo '*) [ "$last" = "$FAKE_OWNER_PATH" ] && printf '%s\n' "$FAKE_OWNER_NAME" || exit 1 ;; *) printf 'Version : 2.0.0-1\n' ;; esac
    ;;
  apk:apk)
    case " $* " in *' --who-owns '*) [ "$last" = "$FAKE_OWNER_PATH" ] && printf '%s is owned by %s-1.0-r0\n' "$last" "$FAKE_OWNER_NAME" || exit 1 ;; *) printf '  2.0.0-r0:\n' ;; esac
    ;;
  snap:snap)
    case " $* " in *' list '*) exit 0 ;; *) printf 'channels:\n  latest/stable: 2.0.0\n' ;; esac
    ;;
  brew:brew)
    case " $* " in *' --prefix '*) printf '%s\n' "$FAKE_BREW_PREFIX" ;;
      *' --formula --verbose '*) [ "${FAKE_BREW_KIND:-formula}" = formula ] && printf '%s\n' "$FAKE_OWNER_PATH" || exit 1 ;;
      *' --cask --verbose '*) [ "${FAKE_BREW_KIND:-formula}" = cask ] && printf '%s\n' "$FAKE_OWNER_PATH" || exit 1 ;;
      *' --cask --json=v2 '*) printf '{"casks":[{"version":"2.0.0"}]}\n' ;;
      *' --json=v2 '*) printf '{"formulae":[{"versions":{"stable":"2.0.0"}}]}\n' ;;
      *) exit 1 ;;
    esac
    ;;
  apt-cache:apt)
    printf 'Candidate: %s\n' "${FAKE_CANDIDATE:-2.0.0-1}" ;;
  apt-cache:ambiguous)
    printf 'Candidate: %s\n' "${FAKE_CANDIDATE:-2.0.0-1}" ;;
  dnf:dnf)
    printf '2.0.0\n' ;;
  yum:yum)
    printf 'Version : 2.0.0\n' ;;
  *) exit 1 ;;
esac
EOF
chmod 755 "$tmp/manager"
for tool in dpkg-query rpm dnf yum pacman apk snap brew apt-cache; do ln -s manager "$tmp/$tool"; done

. "$root/manager-detection.sh"

assert_manager() {
  expected=$1
  mode=$2
  owner=$3
  owner_path=$4
  FAKE_MANAGER=$mode FAKE_OWNER_NAME=$owner FAKE_OWNER_PATH=$owner_path FAKE_BREW_PREFIX="$tmp/brew" PATH="$tmp:$PATH" \
    check_now_detect_manager "$owner_path" "$owner_path" "$owner" yes
  [ "$CHECK_NOW_MANAGER" = "$expected" ] || { echo "expected $expected, got $CHECK_NOW_MANAGER" >&2; exit 1; }
  [ "$CHECK_NOW_CANDIDATE" = 2.0.0 ] || { echo "$expected candidate was $CHECK_NOW_CANDIDATE" >&2; exit 1; }
  [ -n "$CHECK_NOW_ARGV" ] || { echo "$expected update argv missing" >&2; exit 1; }
}

for manager in apt dnf pacman apk snap homebrew; do
  owner_path="$tmp/installed/$manager/bin/tool"
  mkdir -p "$(dirname "$owner_path")"
  : >"$owner_path"
  case "$manager" in
    apt) assert_manager apt apt bun "$owner_path" ;;
    dnf) assert_manager dnf dnf bun "$owner_path" ;;
    pacman) assert_manager pacman pacman bun "$owner_path" ;;
    apk) assert_manager apk apk bun "$owner_path" ;;
    snap)
      owner_path="$tmp/installed/snap/deno/42/bin/deno"
      mkdir -p "$(dirname "$owner_path")"; : >"$owner_path"
      FAKE_MANAGER=snap FAKE_OWNER_NAME=deno FAKE_OWNER_PATH="$owner_path" PATH="$tmp:$PATH" check_now_detect_manager "$owner_path" "/snap/deno/42/bin/deno" deno yes
      [ "$CHECK_NOW_MANAGER" = snap ] && [ "$CHECK_NOW_CANDIDATE" = 2.0.0 ] || { echo "snap detection failed" >&2; exit 1; }
      ;;
    homebrew)
      owner_path="$tmp/opt/brew/Cellar/bun/2.0.0/bin/bun"
      mkdir -p "$(dirname "$owner_path")"; : >"$owner_path"
      FAKE_MANAGER=brew FAKE_OWNER_NAME=bun FAKE_OWNER_PATH="$owner_path" FAKE_BREW_PREFIX="$tmp/opt/brew" PATH="$tmp:$PATH" check_now_detect_manager "$owner_path" "$owner_path" bun yes
      [ "$CHECK_NOW_MANAGER" = homebrew ] && [ "$CHECK_NOW_CANDIDATE" = 2.0.0 ] || { echo "Homebrew detection failed" >&2; exit 1; }
      ;;
  esac
done

cask_path="$tmp/opt/brew/Caskroom/codex/2.0.0/Codex.app/Contents/MacOS/codex"
mkdir -p "$(dirname "$cask_path")"; : >"$cask_path"
FAKE_MANAGER=brew FAKE_BREW_KIND=cask FAKE_OWNER_NAME=codex FAKE_OWNER_PATH="$cask_path" FAKE_BREW_PREFIX="$tmp/opt/brew" PATH="$tmp:$PATH" check_now_detect_manager "$cask_path" "$cask_path" codex yes
[ "$CHECK_NOW_MANAGER" = homebrew-cask ] && [ "$CHECK_NOW_CANDIDATE" = 2.0.0 ] && [ "$CHECK_NOW_ARGV" = '["brew","upgrade","--cask","codex"]' ] || { echo "Homebrew cask detection failed" >&2; exit 1; }

owner_path="$tmp/ambiguous/tool"
mkdir -p "$(dirname "$owner_path")"; : >"$owner_path"
FAKE_MANAGER=ambiguous FAKE_OWNER_NAME=bun FAKE_OWNER_PATH="$owner_path" PATH="$tmp:$PATH" check_now_detect_manager "$owner_path" "$owner_path" bun yes
[ "$CHECK_NOW_MANAGER" = ambiguous ] && [ -z "$CHECK_NOW_ARGV" ] || { echo "conflicting ownership was not rejected" >&2; exit 1; }

manual_home="$tmp/manual"
mkdir -p "$manual_home/.bun/bin" "$manual_home/.deno/bin"
touch "$manual_home/.bun/bin/bun" "$manual_home/.deno/bin/deno"
chmod 755 "$manual_home/.bun/bin/bun" "$manual_home/.deno/bin/deno"
FAKE_MANAGER=none PATH="$manual_home/.bun/bin:$tmp:$PATH" check_now_detect_for_tool bun bun bun no
[ "$CHECK_NOW_MANAGER" = bun-install ] && [ "$CHECK_NOW_ARGV" = '["bun","upgrade"]' ] || { echo "Bun manual install was not recognized" >&2; exit 1; }
FAKE_MANAGER=none PATH="$manual_home/.deno/bin:$tmp:$PATH" check_now_detect_for_tool deno deno deno no
[ "$CHECK_NOW_MANAGER" = deno-install ] && [ "$CHECK_NOW_ARGV" = '["deno","upgrade"]' ] || { echo "Deno manual install was not recognized" >&2; exit 1; }

[ "$(check_now_version_from_package '1:2.9.9-r0')" = 2.9.9 ] || { echo "package version normalization failed" >&2; exit 1; }

# A Debian package owner must override the manual Bun path pattern, and the
# result must use the package repository's candidate and command.
bun_home="$tmp/bun-home"
mkdir -p "$bun_home/.bun/bin"
cat >"$bun_home/.bun/bin/bun" <<'EOF'
#!/bin/sh
printf '%s\n' '1.0.0'
EOF
chmod 755 "$bun_home/.bun/bin/bun"
bun_path="$bun_home/.bun/bin/bun"
bun_output=$(printf '%s\n' '{"protocol":2,"id":"bun","mode":"refresh"}' | FAKE_MANAGER=apt FAKE_OWNER_NAME=bun FAKE_OWNER_PATH="$bun_path" PATH="$bun_home/.bun/bin:$tmp:$PATH" "$root/bun/plugin.sh")
printf '%s\n' "$bun_output" | grep -F '"status":"update_available"' | grep -F '"manager":"apt"' | grep -F '"target_version":"2.0.0"' | grep -F '"argv":["sudo","apt-get","install","--only-upgrade","bun"]' >/dev/null || { echo "Bun package-manager result was incorrect: $bun_output" >&2; exit 1; }
no_candidate=$(printf '%s\n' '{"protocol":2,"id":"bun","mode":"refresh"}' | FAKE_MANAGER=apt FAKE_CANDIDATE='(none)' FAKE_OWNER_NAME=bun FAKE_OWNER_PATH="$bun_path" PATH="$bun_home/.bun/bin:$tmp:$PATH" "$root/bun/plugin.sh")
printf '%s\n' "$no_candidate" | grep -F '"status":"unknown"' >/dev/null || { echo "Bun package without a candidate was not unknown: $no_candidate" >&2; exit 1; }
case "$no_candidate" in *'"argv"'*) echo "Bun suggested a command without a package candidate: $no_candidate" >&2; exit 1 ;; esac

# A documented Deno manual install uses its supported self-upgrade command.
deno_home="$tmp/deno-home"
mkdir -p "$deno_home/.deno/bin"
cat >"$deno_home/.deno/bin/deno" <<'EOF'
#!/bin/sh
printf '%s\n' 'deno 1.0.0 (stable, release, x86_64-unknown-linux-gnu)'
EOF
cat >"$tmp/curl" <<'EOF'
#!/bin/sh
printf '%s\n' '{"tag_name":"v2.0.0"}'
EOF
chmod 755 "$deno_home/.deno/bin/deno" "$tmp/curl"
deno_output=$(printf '%s\n' '{"protocol":2,"id":"deno","mode":"refresh"}' | FAKE_MANAGER=none PATH="$deno_home/.deno/bin:$tmp:$PATH" "$root/deno/plugin.sh")
printf '%s\n' "$deno_output" | grep -F '"status":"update_available"' | grep -F '"manager":"deno-install"' | grep -F '"argv":["deno","upgrade"]' >/dev/null || { echo "Deno manual-install result was incorrect: $deno_output" >&2; exit 1; }

echo 'manager detection fixtures passed'
