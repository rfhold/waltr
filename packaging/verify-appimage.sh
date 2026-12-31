#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
cd "$2"
timeout --kill-after=5s 120s env -i PATH="$PATH" HOME="$PWD" LC_ALL=C "$1" --appimage-extract >/dev/null
appdir="$PWD/squashfs-root"
[[ -d $appdir && ! -L $appdir ]]
entries=("$appdir"/*.desktop)
[[ ${#entries[@]} == 1 ]]
desktop=$(realpath -e "${entries[0]}")
[[ -f $desktop && $desktop == "$appdir/"* ]]
command=$(sed -n '/^\[Desktop Entry\]$/,/^\[/s/^Exec=//p' "$desktop")
[[ $command != *$'\n'* ]]
read -r executable _ <<< "$command"
[[ $executable =~ ^[A-Za-z0-9_+.-]+$ ]]
binary=$(realpath -e "$appdir/usr/bin/$executable")
[[ -f $binary && $binary == "$appdir/usr/bin/"* ]]
(ulimit -f 128; timeout --kill-after=5s 10s readelf -h -d "$binary" > header)
grep -Eq 'Class:[[:space:]]+ELF64' header
grep -Eq 'Machine:[[:space:]]+Advanced Micro Devices X86-64' header
grep -q '(NEEDED)' header
libs=$(realpath -e "$appdir/usr/lib")
[[ -d $libs && $libs == "$appdir/"* && $libs != *:* ]]
(ulimit -f 128; timeout --kill-after=5s 30s env -i PATH="$PATH" LC_ALL=C LD_LIBRARY_PATH="$libs" ldd "$binary" > links 2>&1)
if grep -E 'not found|not a dynamic executable|statically linked' links; then
    exit 1
fi
if grep -q 'libasound\.so\.2' links; then
    asound=$(sed -n 's/^[[:space:]]*libasound\.so\.2 => \(.*\) (0x[[:xdigit:]]*)$/\1/p' links)
    [[ -f $asound ]]
fi
