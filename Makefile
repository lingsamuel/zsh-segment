.PHONY: build test check bench dist aur

# 插件从仓库内的固定位置查找服务，不受用户全局 Cargo 缓存目录影响。
export CARGO_TARGET_DIR := $(CURDIR)/target

build:
	cargo build --release --locked

test: build
	cargo test --release --locked
	python3 -B tests/zle.py

check:
	cargo fmt --check
	cargo clippy --release --locked --all-targets -- -D warnings
	for script in *.zsh zsh/*.zsh tests/*.zsh; do zsh -n "$$script" || exit 1; done

bench: build
	python3 -B tests/zle.py --bench

# 两种架构都静态链接 musl，避免受构建机的 glibc 版本限制。
dist: target/x86_64-unknown-linux-musl/release/zsh-segment target/aarch64-unknown-linux-musl/release/zsh-segment
	python3 -B packaging/dist.py

target/%/release/zsh-segment: Makefile Cargo.toml Cargo.lock $(wildcard src/*.rs)
	RUSTFLAGS="-C target-feature=+crt-static --remap-path-prefix=$(CURDIR)=. --remap-path-prefix=$(HOME)/.cargo=/cargo" \
	CARGO_PROFILE_RELEASE_STRIP=symbols cargo zigbuild --release --locked --target $*

aur:
	bash packaging/aur.sh
