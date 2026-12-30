# zsh-segment

用 Zsh 的 Ctrl+方向键按中文词语移动光标，用 Ctrl+Backspace 和 Ctrl+Delete 按词剪切。例如 `修复zsh中文分词问题` 可以依次停在 `修复│zsh│中文│分词│问题` 的词界。

插件保留 ZLE 的英文路径和标点规则。第一次需要中文词界时才启动本机 [jieba-rs](https://github.com/messense/jieba-rs) 进程，多个终端共享词典。连续移动复用当前行的词界。

- [安装与使用](manual/installation.md)
- [设计与验证](docs/design.md)
