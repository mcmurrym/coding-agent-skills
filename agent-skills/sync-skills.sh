#!/usr/bin/env bash
# sync-skills.sh — Interactively choose which shared skills are installed for each agent.
#
# Targets:
#   Claude Code:  ~/.claude/skills/              (created if missing)
#   Codex:        ~/.agents/skills/              (created if missing)
#   Gemini CLI:   ~/.gemini/skills/              (only if already present)
#   OpenCode:     ~/.config/opencode/skills/     (only if OpenCode is installed)
#
# Each skill is installed as a per-skill symlink back into this directory.
# Existing repo-managed links in ~/.codex/skills seed the selection. Saving
# migrates those links and removes links to deselected skills.
#
# Dependencies are declared per skill in SKILL.md frontmatter:
#
#   requires:
#     - other-skill
#
# Selecting a skill auto-selects everything it requires, transitively. Required
# skills stay installed (shown as [+]) for as long as something selected needs them.
#
# Usage:
#   ./sync-skills.sh             Interactive picker (default)
#   ./sync-skills.sh --status    Print current state and exit
#   ./sync-skills.sh --all       Install every skill, no prompt
#   ./sync-skills.sh --none      Remove every skill managed by this repo
#   ./sync-skills.sh --only a b  Install exactly these (plus their requirements)
#   ./sync-skills.sh --help
#
# Picker keys:
#   up / down (or k / j)   move
#   space                  select or deselect
#   a / n                  select all / none
#   r                      reset to what is installed
#   enter                  save and apply
#   q or Esc               quit without changing anything
#
# Without a usable terminal (a pipe, CI, TERM=dumb) the picker falls back to a
# numbered prompt. Color is disabled when NO_COLOR is set, on a dumb terminal,
# or when output is not a terminal.

set -euo pipefail

SHARED_DIR="$(cd "$(dirname "$0")" && pwd)"
CODEX_SKILLS_DIR="$HOME/.agents/skills"
LEGACY_CODEX_SKILLS_DIR="$HOME/.codex/skills"
OPENCODE_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"

TAB="$(printf '\t')"

# ------------------------------------------------------------------ color ---
# Disabled when output is not a terminal, when NO_COLOR is set, or on a dumb
# terminal. Everything below degrades to plain text.

C_RESET=""; C_BOLD=""; C_DIM=""; C_REV=""
C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_RED=""

USE_COLOR=0
setup_colors() {
  if [ -n "${NO_COLOR:-}" ] || [ ! -t 1 ] || [ "${TERM:-dumb}" = "dumb" ]; then
    return 0
  fi
  USE_COLOR=1
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_REV=$'\033[7m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[36m'
  C_RED=$'\033[31m'
}

# ---------------------------------------------------------------- targets ---

TARGET_NAMES=()
TARGET_PATHS=()

add_target() { # name path create_if_missing
  local name="$1" path="$2" create="$3"
  [ -d "$path" ] || [ "$create" = "yes" ] || return 0
  TARGET_NAMES+=("$name")
  TARGET_PATHS+=("$path")
}

discover_targets() {
  TARGET_NAMES=()
  TARGET_PATHS=()
  add_target "Claude Code" "$HOME/.claude/skills" yes
  add_target "Codex"       "$CODEX_SKILLS_DIR"     yes
  add_target "Gemini CLI"  "$HOME/.gemini/skills" no
  if [ -d "$OPENCODE_CONFIG_DIR" ]; then
    add_target "OpenCode" "$OPENCODE_CONFIG_DIR/skills" yes
  fi
}

# ----------------------------------------------------------------- skills ---

ALL_SKILLS=""
DEPS_TABLE=""

discover_skills() {
  local skill_dir name
  ALL_SKILLS=""
  for skill_dir in "$SHARED_DIR"/*/; do
    [ -d "$skill_dir" ] || continue
    name="$(basename "$skill_dir")"
    [ "$name" = ".git" ] && continue
    [ -f "$skill_dir/SKILL.md" ] || continue
    ALL_SKILLS="$ALL_SKILLS$name
"
  done
  ALL_SKILLS="$(printf '%s' "$ALL_SKILLS" | sort)"
}

# Parse "requires:" list items out of the SKILL.md frontmatter.
read_requires() { # skill -> one dep per line
  local skill="$1" file="$SHARED_DIR/$skill/SKILL.md"
  [ -f "$file" ] || return 0
  awk '
    NR == 1 && $0 == "---" { inside = 1; next }
    inside && $0 == "---"  { exit }
    inside && /^requires:[[:space:]]*$/ { collecting = 1; next }
    inside && collecting && /^[[:space:]]*-[[:space:]]+/ {
      sub(/^[[:space:]]*-[[:space:]]+/, "")
      sub(/[[:space:]]+$/, "")
      print
      next
    }
    inside && collecting && /^[^[:space:]]/ { collecting = 0 }
  ' "$file"
}

build_deps_table() {
  local skill dep
  DEPS_TABLE=""
  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    while IFS= read -r dep; do
      [ -n "$dep" ] || continue
      if ! printf '%s\n' "$ALL_SKILLS" | grep -qx "$dep"; then
        echo "warning: $skill requires '$dep', which is not a skill in this directory" >&2
        continue
      fi
      DEPS_TABLE="$DEPS_TABLE$skill$TAB$dep
"
    done <<EOF
$(read_requires "$skill")
EOF
  done <<EOF
$ALL_SKILLS
EOF
}

deps_of() { # skill -> direct deps, one per line
  printf '%s' "$DEPS_TABLE" | awk -F"$TAB" -v s="$1" '$1 == s { print $2 }'
}

# ------------------------------------------------------------- set helpers ---
# Sets are space-padded strings: " a b c "

set_has()  { case "$1" in *" $2 "*) return 0 ;; *) return 1 ;; esac; }
set_add()  { set_has "$1" "$2" && printf '%s' "$1" || printf '%s%s ' "$1" "$2"; }
set_drop() { printf '%s' "${1// $2 / }"; }

EXPLICIT=" "   # what the user has chosen
REQUIRED=" "   # transitive closure of EXPLICIT's requirements

# Expand EXPLICIT into REQUIRED (everything pulled in by something selected).
compute_required() {
  local frontier next skill dep
  REQUIRED=" "
  frontier="$EXPLICIT"
  while [ -n "$(printf '%s' "$frontier" | tr -d ' ')" ]; do
    next=" "
    for skill in $frontier; do
      while IFS= read -r dep; do
        [ -n "$dep" ] || continue
        if ! set_has "$REQUIRED" "$dep"; then
          REQUIRED="$(set_add "$REQUIRED" "$dep")"
          next="$(set_add "$next" "$dep")"
        fi
      done <<EOF
$(deps_of "$skill")
EOF
    done
    frontier="$next"
  done
}

effective_set() { # EXPLICIT + REQUIRED
  local out=" " skill
  for skill in $EXPLICIT $REQUIRED; do
    out="$(set_add "$out" "$skill")"
  done
  printf '%s' "$out"
}

# Which selected skills pull in this one (direct requirers only, for the note).
requirers_of() { # skill -> "a, b"
  local skill="$1" out="" who
  while IFS= read -r who; do
    [ -n "$who" ] || continue
    if set_has "$EXPLICIT" "$who" || set_has "$REQUIRED" "$who"; then
      if [ -z "$out" ]; then out="$who"; else out="$out, $who"; fi
    fi
  done <<EOF
$(printf '%s' "$DEPS_TABLE" | awk -F"$TAB" -v s="$skill" '$2 == s { print $1 }' | sort -u)
EOF
  printf '%s' "$out"
}

# ------------------------------------------------------------ installed state ---

link_points_here() { # link
  local target
  [ -L "$1" ] || return 1
  target="$(readlink "$1")"
  case "$target" in "$SHARED_DIR"/*) return 0 ;; *) return 1 ;; esac
}

legacy_codex_link() { # skill
  # An aliased legacy directory can expose the new links through the old path.
  [ ! -L "$LEGACY_CODEX_SKILLS_DIR" ] &&
    [ ! "$LEGACY_CODEX_SKILLS_DIR" -ef "$CODEX_SKILLS_DIR" ] &&
    link_points_here "$LEGACY_CODEX_SKILLS_DIR/$1"
}

installed_count() { # skill -> number of targets where it is linked
  local skill="$1" i=0 n=0 target
  while [ "$i" -lt "${#TARGET_PATHS[@]}" ]; do
    target="${TARGET_PATHS[$i]}"
    if [ -f "$target/$skill/SKILL.md" ] &&
      { link_points_here "$target/$skill" || [ "$target" -ef "$SHARED_DIR" ]; }; then
      n=$((n + 1))
    fi
    i=$((i + 1))
  done
  printf '%s' "$n"
}

state_label() { # skill -> installed | partial (n/m) | -
  local skill="$1" n total
  n="$(installed_count "$skill")"
  total="${#TARGET_PATHS[@]}"
  if [ "$n" -eq 0 ]; then
    printf '%s' "-"
  elif [ "$n" -eq "$total" ]; then
    printf '%s' "installed"
  else
    printf 'partial %s/%s' "$n" "$total"
  fi
}

seed_from_installed() {
  local skill
  EXPLICIT=" "
  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    if [ "$(installed_count "$skill")" -gt 0 ] ||
      { [ -f "$LEGACY_CODEX_SKILLS_DIR/$skill/SKILL.md" ] && legacy_codex_link "$skill"; }; then
      EXPLICIT="$(set_add "$EXPLICIT" "$skill")"
    fi
  done <<EOF
$ALL_SKILLS
EOF
  compute_required
}

# --------------------------------------------------------------- rendering ---

skill_by_index() { printf '%s\n' "$ALL_SKILLS" | sed -n "${1}p"; }
skill_count()    { printf '%s\n' "$ALL_SKILLS" | grep -c . ; }

NAME_WIDTH=0
compute_width() {
  local skill len
  NAME_WIDTH=0
  while IFS= read -r skill; do
    len=${#skill}
    if [ "$len" -gt "$NAME_WIDTH" ]; then
      NAME_WIDTH="$len"
    fi
  done <<EOF
$ALL_SKILLS
EOF
  return 0
}

targets_line() {
  local i=1
  if [ "${#TARGET_NAMES[@]}" -eq 0 ]; then printf 'none found'; return 0; fi
  printf '%s' "${TARGET_NAMES[0]}"
  while [ "$i" -lt "${#TARGET_NAMES[@]}" ]; do
    printf ', %s' "${TARGET_NAMES[$i]}"
    i=$((i + 1))
  done
}

# One table row. Column widths are applied to the plain text so color codes
# never affect alignment.
row_line() { # index skill cursor(0|1)
  local idx="$1" skill="$2" cursor="$3"
  local mark mark_color note state state_color

  if set_has "$REQUIRED" "$skill"; then
    mark="[+]"; mark_color="$C_YELLOW"
    note="required by $(requirers_of "$skill")"
  elif set_has "$EXPLICIT" "$skill"; then
    mark="[x]"; mark_color="$C_GREEN"
    note=""
  else
    mark="[ ]"; mark_color="$C_DIM"
    note=""
  fi

  if legacy_codex_link "$skill"; then
    note="${note:+$note, }legacy Codex link"
  fi

  state="$(state_label "$skill")"
  case "$state" in
    installed) state_color="$C_GREEN" ;;
    partial*)  state_color="$C_YELLOW" ;;
    *)         state_color="$C_DIM" ;;
  esac

  if [ "$cursor" -eq 1 ]; then
    printf '%s> %3s %s %-*s  %-11s  %s%s\n' \
      "$C_REV$C_BOLD" "$idx" "$mark" "$NAME_WIDTH" "$skill" "$state" "$note" "$C_RESET"
  else
    printf '  %s%3s%s %s%s%s %-*s  %s%-11s%s  %s%s%s\n' \
      "$C_DIM" "$idx" "$C_RESET" \
      "$mark_color" "$mark" "$C_RESET" \
      "$NAME_WIDTH" "$skill" \
      "$state_color" "$state" "$C_RESET" \
      "$C_DIM" "$note" "$C_RESET"
  fi
  return 0
}

header_block() {
  echo ""
  printf '  %sAgent skills%s  %s%s%s\n' "$C_BOLD" "$C_RESET" "$C_DIM" "$SHARED_DIR" "$C_RESET"
  printf '  %sTargets:%s %s\n' "$C_DIM" "$C_RESET" "$(targets_line)"
  echo ""
  printf '  %s%3s %3s %-*s  %-11s  %s%s\n' \
    "$C_DIM" "#" "" "$NAME_WIDTH" "SKILL" "STATE" "NOTE" "$C_RESET"
  return 0
}

legend_block() {
  printf '  %s[x]%s selected   %s[+]%s required by a selection   %s[ ]%s not selected\n' \
    "$C_GREEN" "$C_RESET" "$C_YELLOW" "$C_RESET" "$C_DIM" "$C_RESET"
}

# Plain, non-interactive table (used by --status).
render() {
  local i=0 skill
  compute_width
  header_block
  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    i=$((i + 1))
    row_line "$i" "$skill" 0
  done <<EOF
$ALL_SKILLS
EOF
  echo ""
  legend_block
  echo ""
}


# ------------------------------------------------------------------ apply ---

apply() {
  local wanted skill i target name link added removed total_added=0 total_removed=0
  wanted="$(effective_set)"

  i=0
  while [ "$i" -lt "${#TARGET_PATHS[@]}" ]; do
    target="${TARGET_PATHS[$i]}"
    name="${TARGET_NAMES[$i]}"
    added=0
    removed=0

    if [ -L "$target" ] && [ "$target" -ef "$SHARED_DIR" ]; then
      echo "$name: replacing whole-directory symlink with per-skill symlinks"
      rm "$target"
    fi
    mkdir -p "$target"

    # Remove this repo's broken links and links to skills that are no longer wanted.
    for link in "$target"/*; do
      link_points_here "$link" || continue
      skill="$(basename "$link")"
      if [ ! -f "$link/SKILL.md" ]; then
        rm "$link"
        echo "  $name: removed broken link $skill"
        removed=$((removed + 1))
      elif ! set_has "$wanted" "$skill"; then
        rm "$link"
        echo "  $name: removed $skill"
        removed=$((removed + 1))
      fi
    done

    # Add anything wanted that is not linked yet.
    for skill in $wanted; do
      [ -d "$SHARED_DIR/$skill" ] || continue
      link="$target/$skill"
      if [ ! -e "$link" ] && [ ! -L "$link" ]; then
        ln -s "$SHARED_DIR/$skill" "$link"
        echo "  $name: linked $skill"
        added=$((added + 1))
      elif ! link_points_here "$link"; then
        echo "  $name: skipped $skill because $link already exists" >&2
      fi
    done

    if [ "$added" -eq 0 ] && [ "$removed" -eq 0 ]; then
      echo "  $name: up to date"
    else
      echo "  $name: +$added -$removed"
    fi
    total_added=$((total_added + added))
    total_removed=$((total_removed + removed))
    i=$((i + 1))
  done

  for link in "$LEGACY_CODEX_SKILLS_DIR"/*; do
    skill="${link##*/}"
    legacy_codex_link "$skill" || continue
    if [ -f "$link/SKILL.md" ] && set_has "$wanted" "$skill" &&
      ! link_points_here "$CODEX_SKILLS_DIR/$skill"; then
      # Keep a usable legacy install if the new path was occupied.
      continue
    fi
    rm "$link"
    echo "  Codex: removed legacy link $skill"
    total_removed=$((total_removed + 1))
  done

  echo ""
  echo "Done. $total_added link(s) added, $total_removed removed."
}

# ------------------------------------------------------------- interactive ---

# Read one line from the terminal when there is one, otherwise from stdin so the
# picker can be driven by a pipe in tests and scripts.
REPLY_LINE=""
read_line() {
  if [ -t 0 ]; then
    IFS= read -r REPLY_LINE < /dev/tty
  else
    IFS= read -r REPLY_LINE
  fi
}

resolve_token() { # number or name -> skill name, or empty
  local token="$1" count
  count="$(skill_count)"
  case "$token" in
    ''|*[!0-9]*)
      if printf '%s\n' "$ALL_SKILLS" | grep -qx "$token"; then
        printf '%s' "$token"
      fi
      ;;
    *)
      if [ "$token" -ge 1 ] && [ "$token" -le "$count" ]; then
        skill_by_index "$token"
      fi
      ;;
  esac
}

select_all_skills() {
  local skill
  EXPLICIT=" "
  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    EXPLICIT="$(set_add "$EXPLICIT" "$skill")"
  done <<EOF
$ALL_SKILLS
EOF
  compute_required
}

toggle_skill() { # skill -> sets MSG when it stays locked
  local skill="$1"
  if set_has "$EXPLICIT" "$skill"; then
    EXPLICIT="$(set_drop "$EXPLICIT" "$skill")"
  else
    EXPLICIT="$(set_add "$EXPLICIT" "$skill")"
  fi
  compute_required
  if ! set_has "$EXPLICIT" "$skill" && set_has "$REQUIRED" "$skill"; then
    MSG="$skill stays installed: required by $(requirers_of "$skill")"
  else
    MSG=""
  fi
}

# ---------------------------------------------------------------- full TUI ---

TUI_SAVED_STTY=""
TUI_ACTIVE=0

tui_cleanup() {
  [ "$TUI_ACTIVE" -eq 1 ] || return 0
  TUI_ACTIVE=0
  printf '\033[?25h'          # show cursor
  printf '\033[?1049l'        # leave alternate screen
  [ -n "$TUI_SAVED_STTY" ] && stty "$TUI_SAVED_STTY" 2>/dev/null || true
}

# Returns the pressed key in KEY: up, down, space, enter, home, end, or a letter.
KEY=""
tui_read_key() {
  local k rest
  IFS= read -rsn1 k < /dev/tty || return 1
  case "$k" in
    '')      KEY="enter" ;;
    ' ')     KEY="space" ;;
    $'\033')
      # Escape sequence (arrows, Home/End) or a bare Esc.
      if IFS= read -rsn2 -t 1 rest < /dev/tty; then
        case "$rest" in
          '[A') KEY="up" ;;
          '[B') KEY="down" ;;
          '[C') KEY="right" ;;
          '[D') KEY="left" ;;
          '[H') KEY="home" ;;
          '[F') KEY="end" ;;
          '[5') IFS= read -rsn1 rest < /dev/tty 2>/dev/null || true; KEY="pgup" ;;
          '[6') IFS= read -rsn1 rest < /dev/tty 2>/dev/null || true; KEY="pgdn" ;;
          *)    KEY="esc" ;;
        esac
      else
        KEY="esc"
      fi
      ;;
    *) KEY="$k" ;;
  esac
  return 0
}

tui() {
  local total cursor=1 top=1 height rows skill i screen_rows

  compute_width
  total="$(skill_count)"

  TUI_SAVED_STTY="$(stty -g < /dev/tty 2>/dev/null || true)"
  trap tui_cleanup EXIT INT TERM
  TUI_ACTIVE=1
  printf '\033[?1049h'   # alternate screen, so scrollback survives
  printf '\033[?25l'     # hide cursor

  while :; do
    screen_rows="$( (tput lines 2>/dev/null || echo 24) )"
    height=$((screen_rows - 11))
    if [ "$height" -lt 3 ]; then height=3; fi
    if [ "$height" -gt "$total" ]; then height="$total"; fi

    # Keep the cursor inside the viewport.
    if [ "$cursor" -lt "$top" ]; then top="$cursor"; fi
    if [ "$cursor" -ge $((top + height)) ]; then top=$((cursor - height + 1)); fi
    if [ "$top" -lt 1 ]; then top=1; fi

    printf '\033[H\033[2J'   # home + clear
    header_block

    i="$top"
    while [ "$i" -lt $((top + height)) ] && [ "$i" -le "$total" ]; do
      skill="$(skill_by_index "$i")"
      if [ "$i" -eq "$cursor" ]; then
        row_line "$i" "$skill" 1
      else
        row_line "$i" "$skill" 0
      fi
      i=$((i + 1))
    done

    echo ""
    if [ "$height" -lt "$total" ]; then
      printf '  %s showing %s-%s of %s %s\n' "$C_DIM" "$top" "$((i - 1))" "$total" "$C_RESET"
    fi
    legend_block
    if [ -n "${MSG:-}" ]; then
      printf '  %s%s%s\n' "$C_YELLOW" "$MSG" "$C_RESET"
    else
      echo ""
    fi
    printf '  %s%s%s move  %s%s%s toggle  %s%s%s all  %s%s%s none  %s%s%s reset  %s%s%s save  %s%s%s quit\n' \
      "$C_BOLD" "up/down" "$C_RESET" \
      "$C_BOLD" "space" "$C_RESET" \
      "$C_BOLD" "a" "$C_RESET" \
      "$C_BOLD" "n" "$C_RESET" \
      "$C_BOLD" "r" "$C_RESET" \
      "$C_BOLD" "enter" "$C_RESET" \
      "$C_BOLD" "q" "$C_RESET"

    tui_read_key || break
    case "$KEY" in
      up|k)      if [ "$cursor" -gt 1 ]; then cursor=$((cursor - 1)); fi; MSG="" ;;
      down|j)    if [ "$cursor" -lt "$total" ]; then cursor=$((cursor + 1)); fi; MSG="" ;;
      pgup)      cursor=$((cursor - height)); if [ "$cursor" -lt 1 ]; then cursor=1; fi; MSG="" ;;
      pgdn)      cursor=$((cursor + height)); if [ "$cursor" -gt "$total" ]; then cursor="$total"; fi; MSG="" ;;
      home|g)    cursor=1; MSG="" ;;
      end|G)     cursor="$total"; MSG="" ;;
      space)     toggle_skill "$(skill_by_index "$cursor")" ;;
      a|A)       select_all_skills; MSG="" ;;
      n|N)       EXPLICIT=" "; compute_required; MSG="" ;;
      r|R)       seed_from_installed; MSG="Reset to what is currently installed." ;;
      enter|s|S) break ;;
      q|Q|esc)   tui_cleanup; echo "Cancelled. Nothing changed."; exit 0 ;;
      *)         MSG="" ;;
    esac
  done

  tui_cleanup
  echo ""
  apply
}

# ------------------------------------------------------- numbered fallback ---
# Used when there is no usable terminal (pipes, CI, dumb terminals).

interactive_numbered() {
  local input token skill

  while :; do
    render
    [ -n "${MSG:-}" ] && { echo "  $MSG"; echo ""; MSG=""; }
    printf '  toggle: numbers or names   a=all  n=none  r=reset  s=save  q=quit\n  > '
    if ! read_line; then
      echo ""
      echo "Cancelled. Nothing changed."
      exit 0
    fi
    input="$REPLY_LINE"

    case "$input" in
      q|Q|quit|exit) echo "Cancelled. Nothing changed."; exit 0 ;;
      s|S|save|'')   break ;;
      a|A|all)       select_all_skills ;;
      n|N|none)      EXPLICIT=" "; compute_required ;;
      r|R|reset)     seed_from_installed; MSG="Reset to what is currently installed." ;;
      *)
        for token in $input; do
          skill="$(resolve_token "$token")"
          if [ -z "$skill" ]; then
            MSG="Unknown selection: $token"
            continue
          fi
          toggle_skill "$skill"
        done
        ;;
    esac
  done

  echo ""
  apply
}

interactive() {
  if [ -t 0 ] && [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ]; then
    tui
  else
    interactive_numbered
  fi
}


# ------------------------------------------------------------------- main ---

usage() {
  sed -n '2,/^$/p' "$0" | sed -e '/^$/d' -e 's/^# \{0,1\}//'
}

main() {
  setup_colors
  discover_targets
  discover_skills
  build_deps_table

  if [ -z "$ALL_SKILLS" ]; then
    echo "No skills found in $SHARED_DIR" >&2
    exit 1
  fi
  if [ "${#TARGET_PATHS[@]}" -eq 0 ]; then
    echo "No agent skill directories found." >&2
    exit 1
  fi

  local mode="${1:---interactive}"
  case "$mode" in
    --interactive|"")
      seed_from_installed
      interactive
      ;;
    --status)
      seed_from_installed
      render
      ;;
    --all)
      EXPLICIT=" "
      while IFS= read -r skill; do
        [ -n "$skill" ] || continue
        EXPLICIT="$(set_add "$EXPLICIT" "$skill")"
      done <<EOF
$ALL_SKILLS
EOF
      compute_required
      apply
      ;;
    --none)
      EXPLICIT=" "
      compute_required
      apply
      ;;
    --only)
      shift
      EXPLICIT=" "
      local arg resolved
      for arg in "$@"; do
        resolved="$(resolve_token "$arg")"
        if [ -z "$resolved" ]; then
          echo "Unknown skill: $arg" >&2
          exit 1
        fi
        EXPLICIT="$(set_add "$EXPLICIT" "$resolved")"
      done
      compute_required
      apply
      ;;
    --help|-h)
      usage
      ;;
    *)
      echo "Unknown option: $mode" >&2
      echo "" >&2
      usage >&2
      exit 1
      ;;
  esac
}

main "$@"
