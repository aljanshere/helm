#!/bin/bash
# Usage: HELM_VM=<vm> HELM_LANE=<lane> scripts/verify/caret-walk.sh [launcher|forms|ai|settings|notes]...
# Walks Helm's text fields with `helmctl caret` and prints one tab-separated line per field state: the field, the
# state, the drawn caret's y and height, the text's y and height, the caret center minus the text center in points,
# and ok or FAIL. An empty field is read against its placeholder and a typed one against "dbl", whose letters have
# no descender. Exits 1 when a caret center is more than 1 point from the text center, when the caret is not as tall
# as its line within 2 points, when a chat bar's caret is not back in its place after its lines are gone, or when a
# field gives no reading. With no section it walks them all.
# The lane must hold the lock, with the launcher hidden and Helm Verify launched as the AI Chat recipe says
# (ai-stub.sh and both --env values), on a data folder that `helmctl seed quicklinks --count 1 --fallback` seeded.
set -uo pipefail
: "${HELM_LANE:?HELM_LANE must name the lane that holds the lock}"
dir=$(cd "$(dirname "$0")" && pwd)
bundle=com.aljan.helm.verify
failed=0
caret_y=
# The launcher takes keys with no target; a Helm window takes them with --into.
into=()

ctl() { "$dir/helmctl" "$@"; }

keys() {
  ctl key "$1" --gap-ms 80 ${into[@]+"${into[@]}"} > /dev/null || { echo "caret-walk: key $1 failed" >&2; failed=1; }
}

text() {
  ctl type "$1" --gap-ms 40 ${into[@]+"${into[@]}"} > /dev/null || { echo "caret-walk: type $1 failed" >&2; failed=1; }
}

press() {
  ctl press "$1" > /dev/null || { echo "caret-walk: press $1 failed" >&2; failed=1; }
}

# The hotkey toggles, so a launcher that a section left showing needs a second press.
show_launcher() {
  into=()
  ctl hotkey | grep -q '"visible":true' || ctl hotkey > /dev/null
}

# Clicks the middle of the first Helm element whose Accessibility id matches the pattern. It is a text element unless
# a role is given, because a search field's magnifier carries the field's id too.
click_on() {
  local frame x y width height
  frame=$(ctl ax panel |
    grep -o '"frame":{[^}]*},"id":"'"$1"'",\("placeholder":"[^"]*",\)\{0,1\}"role":"'"${2:-AXText[A-Za-z]*}"'"' | head -1 |
    sed 's/.*"height":\([^,]*\),"width":\([^,]*\),"x":\([^,]*\),"y":\([^}]*\)}.*/\3 \4 \2 \1/')
  read -r x y width height <<< "$frame"
  if [ -z "${height:-}" ]; then
    echo "caret-walk: no element $1" >&2
    failed=1
    return
  fi
  ctl click "$(awk "BEGIN { print $x + $width / 2 }")" "$(awk "BEGIN { print $y + $height / 2 }")" > /dev/null
}

# Prints the focused field's line. The id pattern guards against a step that left the focus somewhere else. With a
# fourth value, the caret must also be within 1 point of that y.
reading() {
  local label=$1 state=$2 id=$3 out drawn verdict
  out=$(ctl caret 2> /dev/null)
  drawn=$(sed -n 's/.*"caret":{"height":\([^,]*\),.*"drawn":{"caret":{"height":\([^,]*\),"y":\([^}]*\)},.*"offset":\([^,]*\),.*"text":{"height":\([^,]*\),"y":\([^}]*\)}}.*/\1 \3 \2 \6 \5 \4/p' <<< "$out")
  if [ -z "$drawn" ] || ! grep -q '"id":"'"$id"'","value"' <<< "$out"; then
    printf '%s\t%s\t-\t-\t-\t-\t-\tFAIL no reading\n' "$label" "$state"
    caret_y=
    failed=1
    return
  fi
  verdict=$(awk -v rest="${4:-}" '{
    offset = $6 < 0 ? -$6 : $6; stub = $1 - $3 < 0 ? $3 - $1 : $1 - $3
    moved = rest == "" ? 0 : ($2 - rest < 0 ? rest - $2 : $2 - rest)
    printf "%s\t%s\t%s\t%s\t%+.2f\t%s", $2, $3, $4, $5, $6, (offset > 1 || stub > 2 || moved > 1 ? "FAIL" : "ok")
  }' <<< "$drawn")
  caret_y=${verdict%%$'\t'*}
  printf '%s\t%s\t%s\n' "$label" "$state" "$verdict"
  case "$verdict" in *FAIL) failed=1 ;; esac
}

# Reads the focused, empty field against its placeholder and against typed text, and leaves it empty.
field() {
  [ "${3:-}" = no-placeholder ] || reading "$1" empty "$2"
  text dbl
  reading "$1" typed "$2"
  keys 'cmd+a delete'
}

# Reads a chat bar as `field` does. The bar grows with its lines, so after several lines are gone the caret must also
# be back where it was before them.
chat_bar() {
  local rest
  reading "$1" empty "$2"
  rest=$caret_y
  field "$1" "$2" no-placeholder
  text dbl
  keys 'shift+return shift+return'
  text dbl
  keys 'cmd+a delete'
  reading "$1, lines cleared" empty "$2" "$rest"
}

launcher() {
  show_launcher
  field "Root search" helm.search
  text calc
  keys cmd+k
  field "Action panel search" helm.actionPanel.search
  keys esc
  keys 'cmd+a delete'
  text fb0
  keys space
  field "Argument field" 'helm.argument.0'
  keys esc
  text "search quicklinks"
  keys return
  field "Pushed list search" helm.search
  keys esc
  text "search emoji"
  keys return
  field "Grid search" helm.search
  keys esc
  text hello
  keys tab
  chat_bar "Quick AI input" helm.ai.input
  keys esc
  keys esc
}

forms() {
  show_launcher
  text "create quicklink"
  keys return
  click_on helm.form.name
  field "Form field" helm.form.name
  click_on helm.form.link
  field "Form long field" helm.form.link
  click_on helm.form.openWith 'AX[A-Za-z]*'
  field "Picker search" helm.picker.search
  keys 'esc esc'
  text "create snippet"
  keys return
  click_on helm.form.text
  field "Form text area" helm.form.text no-placeholder
  click_on helm.form.keyword
  field "Form column field" helm.form.keyword
  keys 'esc esc'
}

ai() {
  show_launcher
  text "ai chat"
  keys return
  into=(--into "$bundle")
  chat_bar "AI Chat input" helm.ai.input
  press Sidebar
  click_on helm.ai.search
  field "Chat sidebar search" helm.ai.search
  press "Chat Settings"
  click_on helm.ai.instructions
  field "Chat Settings instructions" helm.ai.instructions
  # The folder's placeholder is "~", which has no letter to read, and an empty folder shows an error.
  click_on helm.ai.folder
  keys 'cmd+a delete'
  text dbl
  reading "Chat Settings folder" typed helm.ai.folder
  keys 'cmd+a delete'
  text '~'
  keys shift+cmd+m
  field "Model picker search" helm.ai.modelPicker.search
  keys 'esc esc'
  keys cmd+w
}

settings() {
  show_launcher
  keys 'cmd+,'
  into=(--into "$bundle")
  # The focus of a SwiftUI field can be its inner field, which has no id.
  click_on helm.settings.search
  field "Settings search" '\(helm.settings.search\)*'
  press helm.settings.page.commands
  click_on helm.commands.search
  field "Settings commands search" '\(helm.commands.search\)*'
  click_on 'helm.commands.alias.[^"]*'
  field "Settings alias" '\(helm.commands.alias.[^"]*\)*'
  press helm.settings.page.ai
  click_on helm.ai.provider.models.claude-code
  keys 'cmd+a delete'
  field "Settings AI models" '\(helm.ai.provider.models.claude-code\)*'
  text default
  press helm.ai.addProvider
  press Anthropic
  # A secure field shows dots for typed text, which have no line to read.
  click_on 'helm.ai.provider.key.[^"]*'
  reading "Settings API key" empty '\(helm.ai.provider.key.[^"]*\)*'
  keys cmd+w
}

# The notes window takes keys with no target, and its fields have no id.
notes() {
  into=()
  ctl key opt+n --into com.apple.TextEdit > /dev/null
  field "Note body" ''
  keys cmd+k
  field "Notes action search" ''
  keys esc
  keys cmd+p
  field "Notes browse search" ''
  keys esc
  keys cmd+f
  field "Notes find" ''
  keys esc
  text dbl
  keys 'cmd+a cmd+l'
  field "Notes link" ''
  keys esc
  keys 'cmd+a delete'
  keys opt+n
}

sections=("$@")
[ ${#sections[@]} -gt 0 ] || sections=(launcher forms ai settings notes)
for section in "${sections[@]}"; do
  case "$section" in
    launcher | forms | ai | settings | notes) "$section" ;;
    *) echo "caret-walk: no section $section" >&2; exit 1 ;;
  esac
done
exit "$failed"
