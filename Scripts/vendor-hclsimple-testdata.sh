#!/bin/sh
# Copies hclsimple/testdata from the HCL reference version to
# Tests/Vendor/hclsimple/testdata, for the HCLSimple tests.
#
# Usage: Scripts/vendor-hclsimple-testdata.sh
#
# The script fetches the pinned commit below into a new temporary directory
# and deletes it on exit. When updating the pinned HCL reference commit in
# NOTICE, update the commit here too, run this script, and
# run the tests. Do not edit files in Tests/Vendor by hand.
set -eu

commit=94e232b58b12531a80299e3aa7566f345e17c21b

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/swift-hcl-reference.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

git -C "$tmp" init --quiet
git -C "$tmp" fetch --quiet --depth 1 https://github.com/hashicorp/hcl.git "$commit"

output="$root/Tests/Vendor/hclsimple/testdata"

rm -rf "$output"
mkdir -p "$output"
git -C "$tmp" archive --format=tar FETCH_HEAD -- hclsimple/testdata | tar -x -C "$tmp"
cp -R "$tmp/hclsimple/testdata/." "$output/"
