# 安装与使用

在 Linux 或 WSL 中使用 UTF-8 和 Zsh 的 Emacs 键位。需要 Zsh 5.9 系列自带的 `zsh/net/socket`、`zsh/system`、`zsh/zselect` 模块，以及 Make 和 Rust 1.89 或更高版本的构建工具链。

在仓库根目录运行 `make build`。随后在 `~/.zshrc` 加载插件，将路径改为本机的仓库位置。

```zsh
source "$HOME/Projects/zsh-segment/zsh-segment.plugin.zsh"
```

如果使用 Oh My Zsh 或 zsh-autosuggestions，把这一行放在它们和自定义按键绑定之后、zsh-syntax-highlighting 之前。新开的 Zsh 即可使用。

| 快捷键 | 效果 |
| --- | --- |
| Ctrl+← / Ctrl+→ | 移到左侧或右侧的词首，向右也可按词接受自动建议 |
| Ctrl+Backspace / Ctrl+Delete | 向左或向右剪切一个词，Ctrl+Y 可粘回连续剪切的内容 |

普通退格、Delete、Ctrl+W 和 Alt 组合键保持原来的绑定。Ctrl+Backspace 使用 `^H`，终端如果也用这个序列发送 Ctrl+H，两个键的行为会相同。Windows Terminal 若将 Ctrl+方向键分配给窗格导航，切换窗格成功时 Zsh 收不到这个按键。

分词服务由插件按需启动，关闭某一个终端不会停止服务。输入只在本机处理。服务不可用时，移动恢复到 Zsh 的规则，可能剪掉整段中文的操作会保留原文并提示。删除加载行后新开的 Zsh 将使用原来的编辑规则。
