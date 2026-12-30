# zsh-segment

在 Zsh 中用 Ctrl+← / → 按中文词语移动光标，用 Ctrl+Backspace / Delete 按词剪切。例如输入 `修复zsh中文分词问题` 后，可以在这些位置停下。

```text
修复│zsh│中文│分词│问题
数据库│连接│超时
```

插件保留 ZLE 的英文路径和标点规则。第一次需要中文词界时才启动本机 [jieba-rs](https://github.com/messense/jieba-rs) 进程，多个终端共享词典。连续移动复用当前行的词界。

从 [GitHub Releases](https://github.com/lingsamuel/zsh-segment/releases/latest) 下载 Linux x86_64 或 ARM64 预编译包，解压后在 `~/.zshrc` 中加载 `zsh-segment.plugin.zsh`。支持 WSL、Oh My Zsh 和 zsh-autosuggestions。

Arch Linux 用户可选用 AUR 的 [预编译包](https://aur.archlinux.org/packages/zsh-segment-bin) 或 [源码包](https://aur.archlinux.org/packages/zsh-segment)。以 yay 安装预编译包为例。

```zsh
yay -S zsh-segment-bin
```

安装后，在 `~/.zshrc` 中加入以下加载行。

```zsh
source /usr/share/zsh/plugins/zsh-segment/zsh-segment.plugin.zsh
```

- [安装与使用](manual/installation.md)
- [设计与验证](https://github.com/lingsamuel/zsh-segment/blob/master/docs/design.md)
- [MIT 许可证](LICENSE)
