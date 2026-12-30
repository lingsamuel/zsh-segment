#!/usr/bin/env bash
# 在两个独立的 AUR 工作目录里生成可审查的 PKGBUILD 和 .SRCINFO。
# 仅处理本地发布产物，提交和推送由维护者单独完成。
set -euo pipefail

version=$(cargo pkgid --offline --locked -p zsh-segment)
# 工作目录和包名不同时 Cargo 输出 #包名@版本，同名时只输出 #版本。
version=${version##*[@#]}
dist="$PWD/target/dist/$version"
(cd "$dist" && sha256sum --check SHA256SUMS)

checksum() {
    sha256sum "$dist/zsh-segment-$version-$1.tar.gz" | cut -d' ' -f1
}

recipe() {
    local name=$1
    printf '%s\n' '# Maintainer: lingsamuel <lingsamuelgrace at gmail dot com>'
    printf 'pkgname=%s\npkgver=%s\n' "$name" "$version"
    cat <<'COMMON'
pkgrel=1
pkgdesc='Chinese word movement and deletion for Zsh, powered by jieba-rs'
arch=('x86_64' 'aarch64')
url='https://github.com/lingsamuel/zsh-segment'
license=('MIT')
_release="$url/releases/download/v$pkgver"
COMMON
    if [[ $name == zsh-segment-bin ]]; then
        cat <<'BINARY'
depends=('zsh')
provides=("zsh-segment=$pkgver")
conflicts=('zsh-segment')
options=('!strip' '!debug')
source_x86_64=("$_release/zsh-segment-$pkgver-linux-x86_64.tar.gz")
source_aarch64=("$_release/zsh-segment-$pkgver-linux-aarch64.tar.gz")
BINARY
        printf "sha256sums_x86_64=('%s')\n" "$(checksum linux-x86_64)"
        printf "sha256sums_aarch64=('%s')\n" "$(checksum linux-aarch64)"
    else
        cat <<'SOURCE'
depends=('zsh' 'glibc' 'libgcc' 'zstd')
makedepends=('cargo')
source=("$_release/$pkgname-$pkgver-src.tar.gz")
SOURCE
        printf "sha256sums=('%s')\n" "$(checksum src)"
        cat <<'BUILD'

prepare() {
    cd "$pkgname-$pkgver"
    export RUSTUP_TOOLCHAIN=stable
    cargo fetch --locked --target "$(rustc -vV | sed -n 's/^host: //p')"
}

build() {
    cd "$pkgname-$pkgver"
    # Use Arch's libzstd. GCC's slim LTO objects cannot be linked by rust-lld.
    RUSTUP_TOOLCHAIN=stable ZSTD_SYS_USE_PKG_CONFIG=1 CARGO_NET_OFFLINE=true make build
}

check() {
    cd "$pkgname-$pkgver"
    RUSTUP_TOOLCHAIN=stable ZSTD_SYS_USE_PKG_CONFIG=1 cargo test --release --frozen
}
BUILD
    fi
    cat <<'INSTALL'

package() {
    cd "$srcdir/zsh-segment-$pkgver"
    local plugin="$pkgdir/usr/share/zsh/plugins/zsh-segment"
    install -Dm644 zsh-segment.plugin.zsh -t "$plugin"
    install -Dm644 zsh/*.zsh -t "$plugin/zsh"
    install -Dm755 bin/zsh-segment -t "$pkgdir/usr/lib/zsh-segment"
    ln -sr "$pkgdir/usr/lib/zsh-segment" "$plugin/bin"
    install -Dm644 LICENSE licenses/*.txt -t "$pkgdir/usr/share/licenses/$pkgname"
    install -Dm644 manual/installation.md -t "$pkgdir/usr/share/doc/$pkgname"
}
INSTALL
}

for name in zsh-segment zsh-segment-bin; do
    directory="target/aur/$name"
    mkdir -p "$directory"
    recipe "$name" > "$directory/PKGBUILD"
    (cd "$directory" && makepkg --printsrcinfo > .SRCINFO)
done
