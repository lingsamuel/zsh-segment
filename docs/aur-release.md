# GitHub Release 与 AUR 同步

维护者发布正式版时，GitHub Actions 同步更新 `zsh-segment` 和 `zsh-segment-bin`。发布前仍需检查依赖、许可证和安装布局是否有变化，参见 [AUR 提交规范](https://wiki.archlinux.org/title/AUR_submission_guidelines)。

## 触发与补发

- 向 GitHub 发布 `v主版本.次版本.修订版本` 格式的正式 Release。草稿、预发布、普通推送和单独创建标签均不触发 AUR 发布。
- 附件应在发布时齐备，包括 `make dist` 生成的源码包、Linux x86_64 和 aarch64 预编译包、`SHA256SUMS`。用 GitHub 网页或本地 gh 发布即可。将来若改由其他 Actions 工作流用 `GITHUB_TOKEN` 创建 Release，需显式触发本工作流，[GitHub 不会自动串联这两个事件](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow)。
- 可从 Actions → Publish AUR → Run workflow 选择 `master`，对最新稳定版进行检查。默认只验证，不改 AUR。需要补发时关闭 `dry_run`。已发布版本与配方相同则跳过，版本回退或同版本内容不一致时停止，由维护者处理。

## 验证与推送

1. 验证任务下载实际发布的三个归档和校验文件，核对三个归档的 SHA256。在 x86_64 的 Arch Linux 容器中复用发布标签的 `make aur`，分别构建两份包并对解包后的插件运行 ZLE 测试，包括 zsh-autosuggestions 兼容性。任一步失败都不会调用 AUR 写入步骤。
2. 独立的推送任务只接收两套 PKGBUILD 和 .SRCINFO 作为待提交文件，不执行这些文件。先检查两个 AUR 仓库，再逐个推送，禁止强制推送。推送串行执行，部分成功时可安全重跑。
3. GitHub 的 `aur` 环境只允许 `master` 分支和 `v*` 标签。只有推送步骤读取环境密钥 `AUR_SSH_PRIVATE_KEY`，使用固定的 AUR SSH 主机公钥。CI 专用公钥绑定在维护者的 AUR 账号上，与本地发布密钥分开管理。
