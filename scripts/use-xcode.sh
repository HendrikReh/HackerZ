# Source this. Swift Testing needs full Xcode. Honor an explicit selection. When only the
# standalone tools are selected, also look on the volume that holds this checkout.
# Same approach as Folio/scripts/check-local.sh.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" == /Library/Developer/CommandLineTools ]]; then
    applications=(/Applications)
    if [[ "$PWD" == /Volumes/* ]]; then
        path_on_volume="${PWD#/Volumes/}"
        applications+=("/Volumes/${path_on_volume%%/*}/Applications")
    fi
    for directory in "${applications[@]}"; do
        if [[ -x "$directory/Xcode.app/Contents/Developer/usr/bin/xcodebuild" ]]; then
            export DEVELOPER_DIR="$directory/Xcode.app/Contents/Developer"
            break
        fi
    done
fi
