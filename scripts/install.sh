#!/bin/sh
# Installs Thews: curl -fsSL https://github.com/ulughbeck/thews/releases/latest/download/install.sh | sh
# install.sh FROM takes a thews-VERSION-SYSTEM.tar.gz or its https:// address instead of the newest version.
# install.sh --rollback returns to the version before. THEWS_RELEASES is another place that has releases, and the file `latest` there.
# Everything goes to THEWS_HOME, which is ~/.thews by default, and the command thews to THEWS_BIN, ~/.local/bin by default.
# A release has its checksum beside it, in a file with .sha256 at the end. Nothing changes unless it matches.
set -eu
# All of it is one function, so that half a download does nothing.
main() {
releases="${THEWS_RELEASES:-https://github.com/ulughbeck/thews/releases/latest/download}"
home="${THEWS_HOME:-$HOME/.thews}" bin="${THEWS_BIN:-$HOME/.local/bin}"
say() { echo "$*"; }
stop() { echo "install.sh: $*" >&2; exit 1; }
[ $# -le 1 ] || stop "usage: install.sh [FROM], or install.sh --rollback"
from="${1:-latest}"

# Points a link somewhere else in one step, so that it always leads to a whole version.
point() { ln -s "$2" "$home/.$1.new" && { mv -fh "$home/.$1.new" "$home/$1" 2>/dev/null || mv -fT "$home/.$1.new" "$home/$1"; }; }
now() { readlink "$home/$1" 2>/dev/null || :; }

if [ "$from" = --rollback ]; then
  old=$(now previous); cur=$(now current)
  [ -n "$old" ] && [ -x "$home/$old/bin/thews" ] || stop "there's no version to go back to"
  point previous "$cur"; point current "$old"
  say "Back to version ${old#versions/}. Your data stays as it is."
  exit 0
fi

case "$(uname -sm)" in
  "Darwin arm64") system=macos-arm64;;
  "Linux x86_64") system=linux-x86_64;;
  "Linux aarch64") system=linux-arm64;;
  *) stop "there's no Thews for $(uname -sm). It needs macOS on Apple silicon, or Linux on x86-64 or arm64";;
esac
if [ "$(uname -s)" = Linux ] && ! getconf GNU_LIBC_VERSION >/dev/null 2>&1; then stop "Thews needs a Linux with glibc, such as Debian, Ubuntu or Fedora. Alpine doesn't have it"; fi
if [ "$system" = linux-x86_64 ] && ! grep -qw avx2 /proc/cpuinfo; then stop "Thews needs a processor with AVX2: Intel from 2013 on, or AMD from 2017 on. In a virtual machine, pass on the features of the real processor"; fi

# Linux keeps libcurl, which Thews uses, in a package that small systems lack.
needs() { [ "$system" = macos-arm64 ] || printf '\n%s' "If a library is missing: sudo apt install ca-certificates clang libcurl4t64 tzdata xz-utils (libcurl4 on Debian 12 and Ubuntu 22.04)"; }

mkdir -p "$home/versions"; chmod 700 "$home"
tmp=$(mktemp -d "$home/.install.XXXXXX")
trap 'chmod -R u+w "$tmp" 2>/dev/null || :; rm -rf "$tmp"' EXIT
trap 'exit 130' INT TERM
fetch() { curl -fL --proto =https --proto-redir =https --retry 2 -sS -o "$1" "$2" || stop "can't download $2"; }
if [ "$from" = latest ]; then
  case "$releases" in https://*) ;; *) stop "THEWS_RELEASES must be an https:// address";; esac
  fetch "$tmp/latest" "${releases%/}/latest"
  latest=$(head -n 1 "$tmp/latest")
  case "$latest" in *[!0-9A-Za-z.-]*|"") stop "$releases/latest doesn't name a version";; esac
  if [ "$(now current)" = "versions/$latest" ]; then say "Version $latest is the newest, and it's installed."; exit 0; fi
  from="${releases%/}/thews-$latest-$system.tar.gz"
fi
case "$from" in
  https://*)
    say "Downloading $from"
    fetch "$tmp/release" "$from"; fetch "$tmp/release.sha256" "$from.sha256";;
  *://*) stop "the address must start with https://";;
  *) [ -f "$from" ] && [ -f "$from.sha256" ] || stop "$from and $from.sha256 must both be there"
    cp "$from" "$tmp/release"; cp "$from.sha256" "$tmp/release.sha256";;
esac
want=$(cut -d' ' -f1 "$tmp/release.sha256")
got=$({ command -v sha256sum >/dev/null && sha256sum "$tmp/release" || shasum -a 256 "$tmp/release"; } | cut -d' ' -f1)
[ -n "$want" ] && [ "$got" = "$want" ] || stop "the checksum is wrong, so nothing was installed. The file has $got, and it should be $want"

mkdir "$tmp/new"
tar -xzf "$tmp/release" -C "$tmp/new" || stop "the release can't be unpacked"
[ -f "$tmp/new/RELEASE" ] || stop "this isn't a Thews release"
read -r version for < "$tmp/new/RELEASE"
case "$version" in *[!0-9A-Za-z.-]*|"") stop "this release has a strange version";; esac
[ "$for" = "$system" ] || stop "this release is for $for, and this computer is $system"
"$tmp/new/bin/thews" --version >/dev/null 2>"$tmp/why" || stop "this version doesn't run here: $(head -c 600 "$tmp/why")$(needs)"

cur=$(now current)
# The same version again, such as a build of one's own: the one in place moves aside first.
[ ! -e "$home/versions/$version" ] || mv "$home/versions/$version" "$tmp/old"
mv "$tmp/new" "$home/versions/$version"
if [ "$cur" != "versions/$version" ]; then
  [ -z "$cur" ] || point previous "$cur"
  point current "versions/$version"
fi
# Only what current and previous need stays.
for v in "$home"/versions/*; do
  n="versions/$(basename "$v")"
  [ "$n" = "$(now current)" ] || [ "$n" = "$(now previous)" ] || { chmod -R u+w "$v"; rm -rf "$v"; }
done
mkdir -p "$bin"
if [ -e "$bin/thews" ] && [ "$(readlink "$bin/thews" 2>/dev/null)" != "$home/current/bin/thews" ]; then say "$bin/thews is something else, so it was left alone. Run $home/current/bin/thews instead."; else ln -sfn "$home/current/bin/thews" "$bin/thews"; fi
say "Installed Thews $version."
if [ "$system" = macos-arm64 ]; then
  # Apple's Clang only makes WebAssembly, which apps are, from version 27 of its tools on.
  can=""
  for cc in "${BLOOD_CC:-}" /Library/Developer/CommandLineTools/usr/bin/clang /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang /opt/homebrew/opt/llvm/bin/clang; do
    [ -z "$cc" ] || ! "$cc" --print-targets 2>/dev/null | grep -q wasm32 || can=1
  done
  [ -n "$can" ] || say "To make apps, Thews also needs Apple's command line tools 27 or later: xcode-select --install, or Software Update if you have older ones. Homebrew's Clang works too: brew install llvm"
else
  case "$system" in linux-x86_64) need=16;; *) need=18;; esac
  major=$("${BLOOD_CC:-clang}" --version 2>/dev/null | sed -n 's/.*clang version \([0-9]*\).*/\1/p' | head -n 1)
  [ "${major:-0}" -ge "$need" ] || say "Thews also needs Clang $need or later${major:+, and this one is $major}. On Debian or Ubuntu: sudo apt install clang. If that is older, install clang-19 and set BLOOD_CC=clang-19"
fi
[ "$system" = macos-arm64 ] || command -v xz >/dev/null || say "To unpack its browser, Thews also needs xz. On Debian or Ubuntu: sudo apt install xz-utils"
# An upgrade needs no first steps.
[ -z "$cur" ] || exit 0
case ":$PATH:" in
  *":$bin:"*) say "Start it, and open its dashboard, with: thews";;
  *) case "${SHELL:-}" in */zsh) rc="~/.zprofile";; */bash) [ "$system" = macos-arm64 ] && rc="~/.bash_profile" || rc="~/.bashrc";; *) rc="~/.profile";; esac
    say "Start it, and open its dashboard, with: $bin/thews"
    say "For plain \"thews\", add its folder to your PATH and open a new terminal: echo 'export PATH=\"$bin:\$PATH\"' >> $rc";;
esac
}
main "$@"
