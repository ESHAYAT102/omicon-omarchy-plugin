#!/bin/bash
set -euo pipefail

if [[ ${1:-} != --fixtures-only ]]; then
  test -x ./choose-image
  python3 -c 'compile(open("choose-image", encoding="utf-8").read(), "choose-image", "exec")'
  python3 -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk'
  ! grep -q 'QtQuick.Dialogs\|FileDialog' Panel.qml
  grep -q '"barWidget": "BarWidget.qml"' manifest.json
  omarchy plugin validate .
fi

test_dir=$(mktemp -d)
trap 'rm -rf -- "$test_dir"' EXIT
mkdir -p "$test_dir/home" "$test_dir/system/applications"
printf 'P3\n1 1\n255\n255 0 0\n' >"$test_dir/home/icon.ppm"
printf '[Desktop Entry]\nName=Test App\nType=Application\nExec=true\nIcon=old\n' >"$test_dir/system/applications/test.app.desktop"

run_icon() {
  HOME="$test_dir/home" XDG_DATA_HOME="$test_dir/share" XDG_DATA_DIRS="$test_dir/system" \
    XDG_STATE_HOME="$test_dir/state" ./apply-icon "$@"
}

run_icon apply test.app '~/icon.ppm'

desktop="$test_dir/share/applications/test.app.desktop"
test -f "$desktop"
test "$(grep -c '^Icon=' "$desktop")" = 1
grep -q '^Name=Test App$' "$desktop"
desktop-file-validate "$desktop"
run_icon list | grep -q '^test.app'
run_icon revert test.app
test ! -e "$desktop"

cp "$test_dir/system/applications/test.app.desktop" "$desktop"
sed -i 's/^Icon=.*/Icon=user-original/' "$desktop"
run_icon apply test.app '~/icon.ppm'
sed -i 's/^Exec=.*/Exec=changed --flag/' "$desktop"
printf '\n[Desktop Action Extra]\nName=Extra\nExec=extra\nIcon=action-icon\n' >>"$desktop"
chmod 700 "$desktop"
run_icon revert test.app
grep -q '^Icon=user-original$' "$desktop"
grep -q '^Exec=changed --flag$' "$desktop"
grep -q '^Icon=action-icon$' "$desktop"
test "$(stat -c %a "$desktop")" = 700

sed -i '/^Icon=user-original$/d' "$desktop"
run_icon apply test.app '~/icon.ppm'
run_icon revert test.app
test "$(grep '^Icon=' "$desktop")" = 'Icon=action-icon'

mv "$desktop" "$test_dir/reverted.desktop"
run_icon apply test.app '~/icon.ppm'
sed -i 's/^Name=.*/Name=My App/' "$desktop"
run_icon revert test.app
grep -q '^Name=My App$' "$desktop"
grep -q '^Icon=old$' "$desktop"

sed 's/$/\r/' "$test_dir/system/applications/test.app.desktop" >"$test_dir/crlf.desktop"
cp "$test_dir/crlf.desktop" "$desktop"
run_icon apply test.app '~/icon.ppm'
run_icon list | grep -q '^test.app'
run_icon revert test.app
cmp "$test_dir/crlf.desktop" "$desktop"

rm "$desktop"
run_icon apply test.app '~/icon.ppm'
printf '[Desktop Entry]\nName=Mine\nType=Application\nExec=true\nIcon=mine\n' >"$desktop"
run_icon apply test.app '~/icon.ppm'
run_icon revert test.app
grep -q '^Icon=mine$' "$desktop"

run_icon apply test.app '~/icon.ppm'
cp "$desktop" "$test_dir/applied.desktop"
mkdir "$test_dir/bin"
for tool in awk mv; do
  printf '#!/bin/bash\nexit 1\n' >"$test_dir/bin/$tool"
  chmod +x "$test_dir/bin/$tool"
  if PATH="$test_dir/bin:$PATH" run_icon revert test.app; then exit 1; fi
  rm "$test_dir/bin/$tool"
  cmp "$test_dir/applied.desktop" "$desktop"
  test -z "$(find "$test_dir/share/applications" -name '*.desktop.*')"
done
run_icon revert test.app
grep -q '^Icon=mine$' "$desktop"
