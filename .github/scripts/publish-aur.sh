#!/usr/bin/env bash
# 推送任务只把已验证的配方当作数据，不在有 AUR 权限的环境里运行 makepkg。
set -euo pipefail
tag=$1
dry_run=$2
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $dry_run =~ ^(true|false)$ ]]
version=${tag#v}
packages=(zsh-segment zsh-segment-bin)
pending=()
push_args=()
if [[ $dry_run == true ]]; then
    echo 'Dry run: no changes will be pushed to AUR.'
    push_args+=(--dry-run)
fi

# 先检查两份包，避免第二份配方有误时只发布第一份。
for name in "${packages[@]}"; do
    git clone --quiet --branch master "ssh://aur@aur.archlinux.org/$name.git" "$name"
    old=$(awk '$1 == "pkgver" {print $3}' "$name/.SRCINFO")
    info="recipes/$name/.SRCINFO"
    grep -Fxq "pkgbase = $name" "$info"
    [[ $(awk '$1 == "pkgver" {print $3}' "$info") == "$version" ]]

    install -m644 "recipes/$name/PKGBUILD" "$info" "$name/"
    git -C "$name" add -- PKGBUILD .SRCINFO
    if git -C "$name" diff --cached --quiet; then
        echo "$name $version is already up to date."
        # 演练时仍要连接 git-receive-pack，验证 CI 密钥可以访问写入端点。
        if [[ $dry_run == true ]]; then pending+=("$name"); fi
        continue
    fi
    # 两个包均使用三段数字版本，必须严格递增，不能覆盖同一版本的人工修订。
    if [[ ! $old =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
        ! printf '%s\n' "$old" "$version" | LC_ALL=C sort --version-sort --unique --check=quiet; then
        echo "::error::$name is at $old. Refusing to replace it with $version."
        exit 1
    fi
    git -C "$name" -c user.name='github-actions[bot]' \
        -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
        commit -m "release: $name: 同步 $tag"
    pending+=("$name")
done

for name in "${pending[@]}"; do
    git -C "$name" push "${push_args[@]}" origin HEAD:refs/heads/master
done
