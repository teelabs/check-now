# Shared, read-only package ownership and update-candidate detection for the
# built-in adapters. Source this file after resolving the command path.

check_now_resolve_path() {
  _cn_path=$1
  case $_cn_path in
    /*) ;;
    *) _cn_path=$(command -v "$_cn_path" 2>/dev/null || printf '%s' "$_cn_path") ;;
  esac
  _cn_hops=0
  while [ -L "$_cn_path" ] && [ "$_cn_hops" -lt 40 ]; do
    _cn_link=$(readlink "$_cn_path" 2>/dev/null) || break
    case $_cn_link in
      /*) _cn_path=$_cn_link ;;
      *) _cn_path=$(dirname -- "$_cn_path")/$_cn_link ;;
    esac
    _cn_hops=$((_cn_hops + 1))
  done
  _cn_dir=$(CDPATH= cd -P -- "$(dirname -- "$_cn_path")" 2>/dev/null && pwd) || {
    printf '%s\n' "$_cn_path"
    return
  }
  printf '%s/%s\n' "$_cn_dir" "${_cn_path##*/}"
}

check_now_version_from_package() {
  # Keep only a numeric major.minor[.patch] portion for comparison with the
  # runtime's own --version output. The original package version is not used
  # as a shell argument or interpolated into protocol JSON.
  printf '%s\n' "$1" | sed -E 's/^[0-9]+://' | sed -nE 's/^[^0-9]*([0-9]+\.[0-9]+(\.[0-9]+)?).*/\1/p' | head -n 1
}

check_now_manager_set() {
  CHECK_NOW_MANAGER=$1
  CHECK_NOW_PACKAGE=$2
  CHECK_NOW_CANDIDATE=$3
  CHECK_NOW_ARGV=$4
}

check_now_record_owner() {
  if [ "$_cn_owner_count" -eq 0 ]; then
    _cn_owner_manager=$1
    _cn_owner_package=$2
    _cn_owner_count=1
  elif [ "$1:$2" != "$_cn_owner_manager:$_cn_owner_package" ]; then
    _cn_owner_count=2
  fi
}

check_now_detect_manager() {
  # Inputs: PATH entry, resolved executable, comma-separated package aliases.
  # Outputs are globals so callers can keep the result without subprocess
  # serialization. Package names are validated before entering JSON/argv.
  _cn_path=$1
  _cn_real=$2
  _cn_aliases=$3
  _cn_lookup_candidate=${4:-yes}
  CHECK_NOW_MANAGER=
  CHECK_NOW_PACKAGE=
  CHECK_NOW_CANDIDATE=
  CHECK_NOW_ARGV=
  _cn_owner_count=0
  _cn_owner_manager=
  _cn_owner_package=

  for _cn_file in "$_cn_path" "$_cn_real"; do
    [ -n "$_cn_file" ] || continue
    if command -v dpkg-query >/dev/null 2>&1; then
      _cn_owner=$(dpkg-query -S -- "$_cn_file" 2>/dev/null | sed -n '1s/: .*//p')
      if [ -n "$_cn_owner" ]; then
        check_now_record_owner apt "$_cn_owner"
      fi
    fi
    if command -v rpm >/dev/null 2>&1; then
      _cn_owner=$(rpm -qf --qf '%{NAME}\n' -- "$_cn_file" 2>/dev/null | head -n 1)
      if [ -n "$_cn_owner" ]; then
        if command -v dnf >/dev/null 2>&1; then
          check_now_record_owner dnf "$_cn_owner"
        elif command -v yum >/dev/null 2>&1; then
          check_now_record_owner yum "$_cn_owner"
        fi
      fi
    fi
    if command -v pacman >/dev/null 2>&1; then
      _cn_owner=$(pacman -Qqo -- "$_cn_file" 2>/dev/null | head -n 1)
      if [ -n "$_cn_owner" ]; then
        check_now_record_owner pacman "$_cn_owner"
      fi
    fi
    if command -v apk >/dev/null 2>&1; then
      _cn_owner_record=$(apk info --who-owns "$_cn_file" 2>/dev/null | sed -n 's/.* is owned by \([^[:space:]]*\)$/\1/p' | head -n 1)
      _cn_owner=
      _cn_old_ifs=$IFS; IFS=,
      for _cn_alias in $_cn_aliases; do
        IFS=$_cn_old_ifs
        case "$_cn_owner_record" in "$_cn_alias"-[0-9]*) _cn_owner=$_cn_alias; break ;; esac
        IFS=,
      done
      IFS=$_cn_old_ifs
      [ -n "$_cn_owner" ] || _cn_owner=$(printf '%s\n' "$_cn_owner_record" | sed -E 's/-[0-9].*$//')
      if [ -n "$_cn_owner" ]; then
        check_now_record_owner apk "$_cn_owner"
      fi
    fi
  done

  # Snap applications are installed under /snap/<name>/<revision>/...;
  # verify that the snap database recognizes the inferred package.
  case "$_cn_real" in
    /snap/*/*/*)
      _cn_owner=$(printf '%s\n' "$_cn_real" | cut -d/ -f3)
      if command -v snap >/dev/null 2>&1 && snap list "$_cn_owner" >/dev/null 2>&1; then
        check_now_record_owner snap "$_cn_owner"
      fi
      ;;
  esac

  # Homebrew has no portable file-ownership query. Confirm an alias is
  # installed and that its recorded files contain this executable.
  if command -v brew >/dev/null 2>&1; then
    _cn_prefix=$(brew --prefix 2>/dev/null || true)
    case "$_cn_real" in
      "$_cn_prefix"/*)
        _cn_old_ifs=$IFS; IFS=,
        for _cn_owner in $_cn_aliases; do
          IFS=$_cn_old_ifs
          [ -n "$_cn_owner" ] || continue
          _cn_files=$(brew list --formula --verbose "$_cn_owner" 2>/dev/null || true)
          if printf '%s\n' "$_cn_files" | while IFS= read -r _cn_line; do [ "$_cn_line" = "$_cn_real" ] && exit 0; done; then
            check_now_record_owner homebrew "$_cn_owner"
          else
            _cn_files=$(brew list --cask --verbose "$_cn_owner" 2>/dev/null || true)
            if printf '%s\n' "$_cn_files" | while IFS= read -r _cn_line; do [ "$_cn_line" = "$_cn_real" ] && exit 0; done; then
              check_now_record_owner homebrew-cask "$_cn_owner"
            fi
          fi
          IFS=,
        done
        IFS=$_cn_old_ifs
        ;;
    esac
  fi

  [ "$_cn_owner_count" -gt 0 ] || return 0
  if [ "$_cn_owner_count" -gt 1 ]; then
    check_now_manager_set ambiguous '' '' ''
    return 0
  fi
  _cn_manager=$_cn_owner_manager
  _cn_owner=$_cn_owner_package
  case $_cn_owner in ''|*[!A-Za-z0-9._+:-]*) check_now_manager_set ambiguous '' '' ''; return 0 ;; esac
  _cn_candidate_raw=
  _cn_argv=
  case $_cn_manager in
    apt)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(apt-cache policy "$_cn_owner" 2>/dev/null | sed -n 's/^[[:space:]]*Candidate:[[:space:]]*//p' | head -n 1); fi
      _cn_argv='["sudo","apt-get","install","--only-upgrade","'"$_cn_owner"'"]' ;;
    dnf)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(dnf repoquery --latest-limit=1 --qf '%{version}' "$_cn_owner" 2>/dev/null | head -n 1); fi
      _cn_argv='["sudo","dnf","upgrade","'"$_cn_owner"'"]' ;;
    yum)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(yum info available "$_cn_owner" 2>/dev/null | sed -n 's/^[[:space:]]*Version[[:space:]]*:[[:space:]]*//p' | head -n 1); fi
      _cn_argv='["sudo","yum","update","'"$_cn_owner"'"]' ;;
    pacman)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(pacman -Si "$_cn_owner" 2>/dev/null | sed -n 's/^[[:space:]]*Version[[:space:]]*:[[:space:]]*//p' | head -n 1); fi
      _cn_argv='["sudo","pacman","-Syu","--","'"$_cn_owner"'"]' ;;
    apk)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(apk policy "$_cn_owner" 2>/dev/null | sed -n 's/^[[:space:]]*\([0-9][^:[:space:]]*\):.*/\1/p' | head -n 1); fi
      _cn_argv='["sudo","apk","upgrade","'"$_cn_owner"'"]' ;;
    snap)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(snap info "$_cn_owner" 2>/dev/null | sed -nE 's/^[[:space:]]*(latest\/)?stable:[[:space:]]*([0-9]+\.[0-9]+(\.[0-9]+)?).*/\2/p' | head -n 1); fi
      _cn_argv='["sudo","snap","refresh","'"$_cn_owner"'"]' ;;
    homebrew)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(brew info --json=v2 "$_cn_owner" 2>/dev/null | sed -nE 's/.*"stable":"([0-9]+\.[0-9]+(\.[0-9]+)?)[^"]*".*/\1/p' | head -n 1); fi
      _cn_argv='["brew","upgrade","'"$_cn_owner"'"]' ;;
    homebrew-cask)
      if [ "$_cn_lookup_candidate" = yes ]; then _cn_candidate_raw=$(brew info --cask --json=v2 "$_cn_owner" 2>/dev/null | sed -nE 's/.*"version":"([0-9]+\.[0-9]+(\.[0-9]+)?)[^"]*".*/\1/p' | head -n 1); fi
      _cn_argv='["brew","upgrade","--cask","'"$_cn_owner"'"]' ;;
  esac
  _cn_candidate=$(check_now_version_from_package "$_cn_candidate_raw")
  check_now_manager_set "$_cn_manager" "$_cn_owner" "$_cn_candidate" "$_cn_argv"
}

check_now_detect_for_tool() {
  _cn_tool=$1
  _cn_cmd=$2
  _cn_aliases=$3
  _cn_lookup_candidate=${4:-yes}
  _cn_path=$(command -v "$_cn_cmd" 2>/dev/null || true)
  [ -n "$_cn_path" ] || return 0
  _cn_real=$(check_now_resolve_path "$_cn_path")
  check_now_detect_manager "$_cn_path" "$_cn_real" "$_cn_aliases" "$_cn_lookup_candidate"
  if [ -z "$CHECK_NOW_MANAGER" ]; then
    check_now_manual_manager "$_cn_tool" "$_cn_path"
  fi
  CHECK_NOW_PATH=$_cn_path
  CHECK_NOW_REAL=$_cn_real
}

check_now_manual_manager() {
  # Documented first-party installers with stable, tool-specific self-upgrade
  # commands. Package database ownership must be checked before this fallback.
  case "$1:$2" in
    bun:*/.bun/bin/bun)
      check_now_manager_set bun-install '' '' '["bun","upgrade"]'
      ;;
    deno:*/.deno/bin/deno)
      check_now_manager_set deno-install '' '' '["deno","upgrade"]'
      ;;
  esac
}
