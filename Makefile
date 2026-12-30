.PHONY: build test check bench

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
