# 安装与使用

适用于 Linux 和 WSL 上使用 UTF-8、Emacs 键位的 Zsh。需要 Zsh 5.9 系列提供的 `zsh/net/socket`、`zsh/system`、`zsh/zselect` 模块。三种安装方式任选一种。

## 预编译包

从 [GitHub Releases](https://github.com/lingsamuel/zsh-segment/releases/latest) 下载与 `uname -m` 对应的 `linux-x86_64` 或 `linux-aarch64` 压缩包和同版本的 `SHA256SUMS`。在下载目录执行以下命令，将版本号换成下载的版本。

```zsh
version=0.1.0
plugin="$HOME/.local/share/zsh/plugins/zsh-segment"
sha256sum --check --ignore-missing SHA256SUMS &&
  mkdir -p "$plugin" &&
  tar -xzf "zsh-segment-$version-linux-$(uname -m).tar.gz" --strip-components=1 -C "$plugin"
```

在 `~/.zshrc` 加载解压后的插件。

```zsh
source "$HOME/.local/share/zsh/plugins/zsh-segment/zsh-segment.plugin.zsh"
```

## Arch Linux

包名 `zsh-segment-bin` 对应预编译版本，`zsh-segment` 对应源码构建版本。两者只能安装一个，安装后在 `~/.zshrc` 加载系统路径。

```zsh
source /usr/share/zsh/plugins/zsh-segment/zsh-segment.plugin.zsh
```

## 从源码构建

需要 Make、C 编译器和 Rust 1.89 或更高版本。下载 `-src.tar.gz` 解压或克隆仓库，在源码根目录运行 `make build`。随后在 `~/.zshrc` 加载插件，将路径改为本机的仓库位置。

```zsh
source "$HOME/Projects/zsh-segment/zsh-segment.plugin.zsh"
```

## 加载顺序和按键

如果使用 Oh My Zsh 或 zsh-autosuggestions，把加载行放在它们和自定义按键绑定之后、zsh-syntax-highlighting 之前。新开的 Zsh 即可使用。

| 快捷键 | 效果 |
| --- | --- |
| Ctrl+← / Ctrl+→ | 移到左侧或右侧的词首，向右也可按词接受自动建议 |
| Ctrl+Backspace / Ctrl+Delete | 向左或向右剪切一个词，Ctrl+Y 可粘回连续剪切的内容 |

普通退格、Delete、Ctrl+W 和 Alt 组合键保持原来的绑定。Ctrl+Backspace 使用 `^H`，终端如果也用这个序列发送 Ctrl+H，两个键的行为会相同。Windows Terminal 若将 Ctrl+方向键分配给窗格导航，切换窗格成功时 Zsh 收不到这个按键。

分词服务由插件按需启动，关闭某一个终端不会停止服务。输入只在本机处理。服务不可用时，移动恢复到 Zsh 的规则，可能剪掉整段中文的操作会保留原文并提示。删除加载行后新开的 Zsh 将使用原来的编辑规则。
