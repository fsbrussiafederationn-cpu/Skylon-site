#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
profile=$(mktemp -d)
trap 'rm -rf -- "$profile"' EXIT
export XDG_DATA_HOME="$profile"
godot --headless --import
for check in verification/*_test.gd verification/physics_stress.gd; do
    name=$(basename "$check" .gd)
    XDG_DATA_HOME="$profile/$name" godot --headless --script "res://$check"
done
