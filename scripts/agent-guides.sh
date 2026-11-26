#!/usr/bin/env bash
# Shared Markdown and file discovery for the guide checks.

guide_files() {
  find . -name .git -prune -o -name AGENTS.md -print0
}

guide_markdown() {
  awk '
    match($0, /^ {0,3}(`{3,}|~{3,})/) {
      marker = substr($0, 1, RLENGTH)
      tail = substr($0, RLENGTH + 1)
      sub(/^ +/, "", marker)
      if (!fence) fence = marker
      else if (index(marker, fence) == 1 && tail ~ /^[[:blank:]]*$/) fence = ""
      print ""
      next
    }
    fence { print ""; next }
    { print }
  ' "$1"
}

guide_triggers() {
  guide_markdown "$1" | awk '
    /^ {0,3}##[[:blank:]]+Guide triggers([[:blank:]]+#+)?[[:blank:]]*$/ { section = 1; next }
    section && /^ {0,3}##?[[:blank:]]/ { section = 0; next }
    section && sub(/^ {0,3}[-+*][[:blank:]]+/, "") {
      sub(/[[:blank:]]+$/, "")
      if ($0 ~ /^`[^`]+`$/) $0 = substr($0, 2, length($0) - 2)
      if (length($0)) { print; count++ }
    }
    END { if (!count) exit 1 }
  '
}
