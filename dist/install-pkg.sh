#!/bin/sh
# Installs clever-pkg, the CleverLang package manager, on its own (no compiler needed):
#
#   curl -fsSL https://pkg.cleverlang.org/install-pkg.sh | sh
#
# It downloads clever-pkg-PLATFORM.tar.gz from pkg.cleverlang.org/releases, checks its size
# and SHA-256 against the .sha256 file next to it, and puts
#   ~/.clever/bin/clever-pkg          the launcher (a short sh script you can read)
#   ~/.clever/libexec/clever-pkg      the program (CleverLang, kernel-sandboxed)
# Programs you install with `clever-pkg install NAME` go into ~/.clever/pkgs/bin.
#
# Environment: CLEVER_PKG_VERSION (default: the latest), CLEVER_RELEASE_URL (default
# https://pkg.cleverlang.org/releases), CLEVER_MODIFY_PATH=yes|no (add ~/.clever/bin and
# ~/.clever/pkgs/bin to PATH in your shell profiles; default: ask at a terminal, else no).
set -eu

die() { printf 'install-pkg: %s\n' "$*" >&2; exit 1; }
ok() { printf '  \342\234\223 %s\n' "$*"; }

base=${CLEVER_RELEASE_URL:-https://pkg.cleverlang.org/releases}
case $base in https://?*) ;; *) die 'the release URL must use HTTPS' ;; esac
[ -n "${HOME:-}" ] || die 'HOME is not set'
home=$HOME/.clever
tilde() { case $1 in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }

case "$(uname -s):$(uname -m)" in
    Darwin:arm64) platform=darwin-arm64 ;;
    Linux:x86_64 | Linux:amd64) platform=linux-x86_64 ;;
    Linux:aarch64 | Linux:arm64) platform=linux-arm64 ;;
    *) die "there is no prebuilt clever-pkg for $(uname -s) $(uname -m) yet" ;;
esac
command -v curl > /dev/null 2>&1 || die 'curl is needed'
command -v tar > /dev/null 2>&1 || die 'tar is needed'
if command -v sha256sum > /dev/null 2>&1; then sha() { sha256sum "$1" | cut -d' ' -f1; }
elif command -v shasum > /dev/null 2>&1; then sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
else die 'sha256sum or shasum is needed'; fi

v=${CLEVER_PKG_VERSION:-}
name=clever-pkg-${v:+$v-}$platform.tar.gz
tmp=$(mktemp -d 2> /dev/null || mktemp -d -t clever-pkg)
trap 'rm -rf "$tmp"' EXIT INT TERM

printf 'Installing clever-pkg%s for %s\n' "${v:+ $v}" "$platform"
curl -fsSL --proto '=https' --tlsv1.2 "$base/$name.sha256" -o "$tmp/sum" ||
    die "cannot download $base/$name.sha256${v:+ (is $v a released version?)}"
read -r want size top < "$tmp/sum" || true
case $want in *[!0-9a-f]* | '') die "a bad checksum file: $base/$name.sha256" ;; esac
[ ${#want} = 64 ] || die "a bad checksum file: $base/$name.sha256"
case $top in clever-pkg-*-"$platform") ;; *) die "a bad checksum file (top directory $top)" ;; esac
curl -fSL --proto '=https' --tlsv1.2 --progress-bar "$base/$name" -o "$tmp/a.tar.gz" || die "cannot download $base/$name"
got_size=$(wc -c < "$tmp/a.tar.gz" | tr -d ' ')
[ "$got_size" = "$size" ] || die "the download is $got_size bytes, the release says $size"
[ "$(sha "$tmp/a.tar.gz")" = "$want" ] || die 'the download does not match its SHA-256'
ok "sha256 $(printf '%s' "$want" | cut -c1-16)... matches ($size bytes)"

# every member under one top directory, no absolute paths, no `..`, no links
tar -tzvf "$tmp/a.tar.gz" > "$tmp/list" || die 'not a tar.gz archive'
while read -r mode _ _ _ _ _ _ _ path _; do
    case $mode in -* | d*) ;; *) die "the archive has a link or special file: $path" ;; esac
done < "$tmp/list"
tar -tzf "$tmp/a.tar.gz" | while read -r p; do
    case $p in "$top" | "$top"/*) ;; *) die "a member outside $top: $p" ;; esac
    case /$p/ in */../*) die "a member with ..: $p" ;; esac
done
mkdir "$tmp/x" && tar -xzf "$tmp/a.tar.gz" -C "$tmp/x" || die 'cannot unpack the archive'
src=$tmp/x/$top
[ -f "$src/bin/clever-pkg" ] && [ -f "$src/libexec/clever-pkg" ] || die 'the archive is not a clever-pkg release'

mkdir -p "$home/bin" "$home/libexec" "$home/pkgs/bin" || die "cannot create $home"
for f in libexec/clever-pkg bin/clever-pkg; do
    cp "$src/$f" "$home/$f.new" && chmod 755 "$home/$f.new" && mv -f "$home/$f.new" "$home/$f" ||
        die "cannot write $home/$f"
done
version=$("$home/bin/clever-pkg" --version) || die 'clever-pkg --version failed'
ok "clever-pkg $version: $(tilde "$home/bin/clever-pkg")"

# ~/.clever/env puts ~/.clever/bin (and ~/.clever/pkgs/bin) on PATH; the toolchain installer
# writes the same file, so a block for pkgs/bin is added to it when it is missing
block() {
    printf '# programs installed with clever-pkg install\n'
    printf 'case ":${PATH}:" in\n    *:"$HOME/.clever/pkgs/bin":*) ;;\n    *) export PATH="$HOME/.clever/pkgs/bin:$PATH" ;;\nesac\n'
}
if [ ! -f "$home/env" ]; then
    {
        printf '# put the clever programs on PATH (written by install-pkg.sh)\n'
        printf 'case ":${PATH}:" in\n    *:"$HOME/.clever/bin":*) ;;\n    *) export PATH="$HOME/.clever/bin:$PATH" ;;\nesac\n'
        block
    } > "$home/env" || die "cannot write $home/env"
elif ! grep -q 'pkgs/bin' "$home/env"; then
    block >> "$home/env" || die "cannot edit $home/env"
fi
env_line='. "$HOME/.clever/env"'

note=
case ":${PATH:-}:" in
    *":$home/bin:"*":$home/pkgs/bin:"* | *":$home/pkgs/bin:"*":$home/bin:"*) ;;
    *)
        answer=${CLEVER_MODIFY_PATH:-}
        if [ -z "$answer" ] && [ -r /dev/tty ] && (: < /dev/tty) 2> /dev/null; then
            printf 'Add ~/.clever/bin and ~/.clever/pkgs/bin to PATH in your shell profiles? [Y/n] '
            read -r answer < /dev/tty || answer=n
            [ -n "$answer" ] || answer=y
        fi
        case $answer in
            [Yy]*)
                zd=${ZDOTDIR:-$HOME}
                changed=
                for f in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.bash_profile" "$zd/.zshenv"; do
                    case $f in
                        */.profile) ;;
                        */.zshenv) [ -f "$f" ] || [ -f "$zd/.zshrc" ] || case ${SHELL:-} in */zsh) ;; *) continue ;; esac ;;
                        *) [ -f "$f" ] || continue ;;
                    esac
                    if [ -f "$f" ] && grep -qxF "$env_line" "$f"; then continue; fi
                    if [ -s "$f" ] && [ -n "$(tail -c 1 "$f")" ]; then printf '\n' >> "$f"; fi
                    printf '%s\n' "$env_line" >> "$f" || die "cannot edit $f"
                    changed="$changed $(tilde "$f")"
                done
                [ -z "$changed" ] || ok "PATH set in$changed"
                note="Open a new shell, or run: $env_line" ;;
            *) note="To run clever-pkg by name, add this to your shell profile: $env_line" ;;
        esac ;;
esac

printf '\nclever-pkg is installed. Try:\n  clever-pkg search json\n  clever-pkg add json            (in a project with clever.toml)\n  clever-pkg install <name>     (programs go to ~/.clever/pkgs/bin)\n'
[ -z "$note" ] || printf '\n%s\n' "$note"
