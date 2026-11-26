#!/usr/bin/env bash
# Run from the repository root.
set -euo pipefail
# shellcheck source=scripts/agent-guides.sh
source "$(dirname "$0")/agent-guides.sh"

references() {
  guide_markdown "$1" | awk '
    function link(text, target) {
      if (!match(text, /^(<[^>]*>|([^[:space:]()]|\\[()]|\([^()]*\))+)/)) return
      target = substr(text, 1, RLENGTH)
      if (target ~ /^</) target = substr(target, 2, length(target) - 2)
      gsub(/\\\(/, "(", target)
      gsub(/\\\)/, ")", target)
      print "link\t" target
    }
    {
      line = $0
      while (match(line, /`+[^`]+`+/)) {
        token = substr(line, RSTART, RLENGTH)
        line = substr(line, 1, RSTART - 1) "code" substr(line, RSTART + RLENGTH)
        sub(/^`+/, "", token)
        sub(/`+$/, "", token)
        print "code\t" token
      }
      if (match(line, /^ {0,3}\[[^][]+\]:[[:blank:]]*/)) link(substr(line, RLENGTH + 1))
      while (match(line, /\][(][[:blank:]]*/)) {
        before = substr(line, 1, RSTART - 1)
        line = substr(line, RSTART + RLENGTH)
        if (index(before, "[")) link(line)
      }
    }
  '
}

markdown_anchors() {
  guide_markdown "$1" | awk '
    function heading(title, base, slug, n, label) {
      while (match(title, /\[[^]]*\]\([^)]*\)/)) {
        label = substr(title, RSTART + 1, RLENGTH - 1)
        sub(/\].*$/, "", label)
        title = substr(title, 1, RSTART - 1) label substr(title, RSTART + RLENGTH)
      }
      gsub(/<[^>]*>/, "", title)
      gsub(/[^[:alnum:]_ -]/, "", title)
      gsub(/ /, "-", title)
      base = slug = tolower(title)
      while (slug in used) slug = base "-" ++n
      used[slug] = 1
      print slug
    }
    {
      rest = $0
      while (match(rest, /<a[[:blank:]][^>]*(id|name)=["\047][^"\047]+["\047]/)) {
        tag = substr(rest, RSTART, RLENGTH)
        rest = substr(rest, RSTART + RLENGTH)
        sub(/^.*(id|name)=["\047]/, "", tag)
        print substr(tag, 1, length(tag) - 1)
      }
      if (sub(/^ {0,3}#{1,6}[[:blank:]]+/, "")) {
        sub(/[[:blank:]]+#+[[:blank:]]*$/, "")
        sub(/[[:blank:]]+$/, "")
        heading($0)
        previous = ""
      } else if (previous != "" && /^ {0,3}(=+|-+)[[:blank:]]*$/) {
        heading(previous)
        previous = ""
      } else previous = $0
    }
  '
}

decode_url() {
  local rest=$1 prefix byte
  while [[ "$rest" =~ %([[:xdigit:]]{2}) ]]; do
    prefix=${rest%%"${BASH_REMATCH[0]}"*}
    rest=${rest#*"${BASH_REMATCH[0]}"}
    # NUL cannot occur in a filesystem path.
    [ "${BASH_REMATCH[1]}" != 00 ] || return 1
    printf -v byte '%b' "\\x${BASH_REMATCH[1]}"
    printf '%s%s' "$prefix" "$byte"
  done
  printf '%s' "$rest"
}

has_matching_file() (
  cd "$1"
  git ls-files -z --cached --others -- ":(glob)$2" |
    (
      found=1
      while IFS= read -r -d '' file; do
        if [ -f "$file" ]; then found=0; fi
      done
      exit "$found"
    )
)

path_exists() {
  local folder=$1 path=$2 kind=$3
  if [[ "$path" == /* ]]; then
    folder=.
    path=${path#/}
  fi
  case "$path" in
    *'*'*|*'?'*|*'['*) has_matching_file "$folder" "$path" ;;
    *)
      if [ "$kind" = trigger ]; then
        [ -f "$folder/$path" ]
      else
        [ -e "$folder/$path" ]
      fi
      ;;
  esac
}

check_reference() {
  local guide=$1 kind=$2 target=$3 folder=${1%/*} path first anchor file anchors
  if [ "$kind" = code ]; then
    [[ "$target" != *[[:space:]]* ]] || return 0
    if [[ "$target" == /* ]]; then
      first=${target#/}
      first=${first%%/*}
      [ -n "$first" ] && [ -e "$first" ] || return 0
    elif [[ "$target" != */* && ! "$target" =~ \.[[:alnum:]]+$ ]]; then
      return 0
    fi
    path_exists "$folder" "$target" code
    return
  fi

  if [[ "$target" == //* || "$target" =~ ^[[:alpha:]][[:alnum:]+.-]*: ]]; then return 0; fi
  path=${target%%#*}
  path=$(decode_url "${path%%\?*}") || return 1
  case "$path" in
    '') file=$guide ;;
    /*) file=.${path} ;;
    *) file=$folder/$path ;;
  esac
  [ -e "$file" ] || return 1
  if [[ "$target" == *'#'?* ]]; then
    anchor=$(decode_url "${target#*#}") || return 1
    [ -f "$file" ] || return 1
    anchors=$(markdown_anchors "$file") || return 1
    grep -Fxq -- "$anchor" <<<"$anchors"
  fi
}

guide_files | (
  status=0
  while IFS= read -r -d '' guide; do
    refs=$(references "$guide")
    while IFS=$'\t' read -r kind target; do
      [ -n "$kind" ] || continue
      if ! check_reference "$guide" "$kind" "$target"; then
        printf '%s has a missing path or anchor in %s\n' "${guide#./}" "$target" >&2
        status=1
      fi
    done <<<"$refs"

    if triggers=$(guide_triggers "$guide"); then
      while IFS= read -r pattern; do
        if ! path_exists "${guide%/*}" "$pattern" trigger; then
          printf '%s Guide triggers pattern matches no file: %s\n' "${guide#./}" "$pattern" >&2
          status=1
        fi
      done <<<"$triggers"
    else
      printf '%s needs a ## Guide triggers section with at least one path or glob\n' "${guide#./}" >&2
      status=1
    fi
  done
  exit "$status"
)
echo 'Agent guide references resolve.'
