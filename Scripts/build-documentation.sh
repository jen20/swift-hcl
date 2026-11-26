#!/bin/sh
# Builds the documentation of every documentation target in .spi.yml, with
# warnings as errors. A symbol link that does not resolve is a warning.
#
# Usage: Scripts/build-documentation.sh [output-directory]
#
# Each target gives one .doccarchive in the output directory. Without one,
# the script writes to a temporary directory and deletes it on exit, so it
# only tests the documentation.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/swift-hcl-documentation.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
output=${1:-$tmp/output}
mkdir -p "$output"

docc=$(xcrun --find docc 2>/dev/null || command -v docc)

cd "$root"
mkdir "$tmp/graphs"
swift build \
  -Xswiftc -emit-symbol-graph -Xswiftc -emit-extension-block-symbols \
  -Xswiftc -emit-symbol-graph-dir -Xswiftc "$tmp/graphs" \
  --scratch-path "$tmp/build"

status=0
sed -n 's/^ *- \([A-Za-z]*\)$/\1/p' .spi.yml >"$tmp/targets"
while read -r target; do
  echo "Documentation of $target"
  mkdir "$tmp/$target"
  # A file such as HCL@Cty.symbols.json holds the extensions that HCL makes
  # to types of Cty.
  cp "$tmp/graphs/$target.symbols.json" "$tmp/$target/"
  for graph in "$tmp/graphs/$target@"*.symbols.json; do
    if [ -e "$graph" ]; then cp "$graph" "$tmp/$target/"; fi
  done

  catalog="Sources/$target/$target.docc"
  if [ ! -d "$catalog" ]; then
    catalog="$tmp/$target.docc"
    mkdir "$catalog"
  fi
  "$docc" convert "$catalog" \
    --additional-symbol-graph-dir "$tmp/$target" \
    --fallback-display-name "$target" \
    --fallback-bundle-identifier "$target" \
    --warnings-as-errors \
    --output-path "$output/$target.doccarchive" || status=1
done <"$tmp/targets"
exit $status
