#!/bin/sh
# Builds clever-pkg for every platform and packs the release files into OUT_DIR:
#   clever-pkg-VERSION-PLATFORM.tar.gz (+ .sha256: "HASH SIZE TOP"), and the same as
#   clever-pkg-PLATFORM.tar.gz (the latest), and install-pkg.sh.
# Each archive holds TOP/bin/clever-pkg (the launcher), TOP/libexec/clever-pkg, LICENSE, NOTICE.
#   tools/pack.sh OUT_DIR      (CLEVER: the compiler; it must support --platform)
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
out=$(mkdir -p "$1" && cd "$1" && pwd)
clv=${CLEVER:-clever}
v=$(sed -n 's/^fun version(): String = "\(.*\)"$/\1/p' "$here/src/main.clvr")
[ -n "$v" ] || { echo 'pack: no version in main.clvr' >&2; exit 1; }
cd "$here"
for p in darwin-arm64 linux-x86_64 linux-arm64; do
    if [ $p = darwin-arm64 ]; then
        "$clv" build . --release > /dev/null; exe=build/clever-pkg
    else
        "$clv" build . --release --platform $p > /dev/null; exe=build/$p/clever-pkg
    fi
    top=clever-pkg-$v-$p
    st=$(mktemp -d)
    mkdir -p "$st/$top/bin" "$st/$top/libexec"
    cp launcher/clever-pkg "$st/$top/bin/clever-pkg"
    cp "$exe" "$st/$top/libexec/clever-pkg"
    [ -f LICENSE ] && cp LICENSE "$st/$top/"
    [ -f NOTICE ] && cp NOTICE "$st/$top/"
    chmod 755 "$st/$top/bin/clever-pkg" "$st/$top/libexec/clever-pkg"
    # reproducible: sorted names, no owners, a fixed time
    find "$st/$top" -exec touch -h -t 202601010000 {} +
    (cd "$st" && find "$top" -print | LC_ALL=C sort > list &&
        COPYFILE_DISABLE=1 tar -cf - --no-recursion --uid 0 --gid 0 --uname root --gname root -T list | gzip -n -9 > "$out/$top.tar.gz")
    rm -rf "$st"
    a=$out/$top.tar.gz
    printf '%s %s %s\n' "$(shasum -a 256 "$a" | cut -d' ' -f1)" "$(wc -c < "$a" | tr -d ' ')" "$top" > "$a.sha256"
    cp "$a" "$out/clever-pkg-$p.tar.gz"; cp "$a.sha256" "$out/clever-pkg-$p.tar.gz.sha256"
    echo "packed $top.tar.gz ($(cut -d' ' -f2 < "$a.sha256") bytes)"
done
sh -n dist/install-pkg.sh
cp dist/install-pkg.sh "$out/install-pkg.sh"
echo "install-pkg.sh"
