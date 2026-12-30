"""从锁定的 Rust 构建结果生成源码包、两个可直接加载的插件包和校验清单。"""

from collections import defaultdict
from hashlib import file_digest
import json
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
import tomllib

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "target"
VERSION = tomllib.loads((ROOT / "Cargo.toml").read_text())["package"]["version"]
NAME = f"zsh-segment-{VERSION}"
ARCHES = ("x86_64", "aarch64")


def cargo_notices():
    """按 Cargo 最终链接的依赖收集许可，优先选用双许可中的 MIT 文本。"""
    target = f"{ARCHES[0]}-unknown-linux-musl"
    packages = json.loads(subprocess.check_output([
        "cargo", "metadata", "--locked", "--offline", "--format-version", "1",
        "--filter-platform", target,
    ]))["packages"]
    tree = subprocess.check_output([
        "cargo", "tree", "--locked", "--offline", "--target", target,
        "--edges", "normal,no-proc-macro", "--prefix", "none", "--format", "{p}",
    ], text=True)
    used = {tuple(line.split()[:2]) for line in tree.splitlines()}
    paths = {p["name"]: Path(p["manifest_path"]).parent for p in packages}
    texts = defaultdict(list)
    for package in packages:
        name, version = package["name"], package["version"]
        if (name, "v" + version) not in used or name in ("zsh-segment", "jieba-rs"):
            continue  # 项目和 jieba-rs 许可单独随包提供。
        directory = Path(package["manifest_path"]).parent
        if name == "include-flate-compress":
            # 该工作区只在主 crate 里附带了 Apache-2.0 正文。
            directory = paths["include-flate"]
        if name == "zstd-sys":
            files = ["LICENSE", "LICENSE.BSD-2-Clause", "LICENSE.BSD-3-Clause"]
        else:
            files = [next(f for f in ("LICENSE-MIT", "LICENSE.MIT", "LICENSE")
                          if (directory / f).is_file())]
        for file in files:
            texts[(directory / file).read_text().strip()].append(f"{name} {version}")
    return "".join(f"{', '.join(names)}\n\n{text}\n\n" for text, names in texts.items())


def archive(directory, output, suffix):
    """固定归档顺序、属主和时间，不将本机用户名或构建时间写入压缩包。"""
    dest = output / f"{NAME}-{suffix}.tar.gz"
    subprocess.run(["tar", "--sort=name", "--numeric-owner", "--owner=0", "--group=0",
                    "--mtime=@0", "-czf", dest, "-C", directory.parent, directory.name],
                   check=True)
    with dest.open("rb") as stream:
        return f"{file_digest(stream, 'sha256').hexdigest()}  {dest.name}\n"


def main():
    releases = TARGET / "dist"
    output = releases / VERSION
    output.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=TARGET) as stage:
        bundle = Path(stage) / NAME
        bundle.mkdir()
        for filename in ("LICENSE", "zsh-segment.plugin.zsh"):
            shutil.copy(ROOT / filename, bundle)
        for subdir in ("zsh", "manual", "licenses"):
            shutil.copytree(ROOT / subdir, bundle / subdir)
        (bundle / "licenses/cargo.txt").write_text(cargo_notices())
        (bundle / "bin").mkdir()
        checksums = []
        for arch in ARCHES:
            binary = TARGET / f"{arch}-unknown-linux-musl/release/zsh-segment"
            shutil.copy(binary, bundle / "bin/zsh-segment")
            checksums.append(archive(bundle, output, f"linux-{arch}"))

        # 源码包使用与检出仓库相同的相对链接，必须排除上一轮的二进制文件。
        (bundle / "bin/zsh-segment").unlink()
        shutil.copy(ROOT / "bin/zsh-segment", bundle / "bin", follow_symlinks=False)
        for filename in ("Cargo.toml", "Cargo.lock", "Makefile", "README.md"):
            shutil.copy(ROOT / filename, bundle)
        for subdir in ("src", "tests", "packaging"):
            shutil.copytree(ROOT / subdir, bundle / subdir, ignore=shutil.ignore_patterns("__pycache__"))
        checksums.append(archive(bundle, output, "src"))
    (output / "SHA256SUMS").write_text("".join(checksums))
    print(output)
    # 一个版本的两个平台、源码及其校验文件作为一组保留。
    previous = [p for p in releases.iterdir() if p != output and (p / "SHA256SUMS").is_file()]
    for old in sorted(previous, key=lambda p: p.stat().st_mtime, reverse=True)[3:]:
        shutil.rmtree(old)


if __name__ == "__main__":
    main()
