#!/bin/sh
# Copies specsuite/tests, the HCL specsuite, from the HCL reference version to
# Tests/Vendor/specsuite/tests, for SpecsuiteTests in HCLExtensionsTests.
#
# Usage: Scripts/vendor-specsuite.sh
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

output="$root/Tests/Vendor/specsuite"

rm -rf "$output"
mkdir -p "$output"
git -C "$tmp" archive --format=tar FETCH_HEAD -- specsuite/tests | tar -x -C "$root/Tests/Vendor"

{
  echo "url: https://github.com/hashicorp/hcl"
  echo "commit: $commit"
  echo "path: specsuite/tests"
} >"$output/UPSTREAM"
