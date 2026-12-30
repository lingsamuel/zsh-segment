# 只在交互式 ZLE 中加载。路径取插件文件所在目录，不依赖用户当前目录。
[[ -o interactive ]] || return 0

typeset -g _zsh_segment_root=${${(%):-%x}:A:h}
source "$_zsh_segment_root/zsh/client.zsh"
source "$_zsh_segment_root/zsh/widgets.zsh"

() {
  emulate -L zsh
  local action
  for action in backward-word forward-word backward-kill-word kill-word; do
    zle -N "zsh-segment-$action" _zsh_segment_edit
  done
  bindkey -M emacs '^[[1;5D' zsh-segment-backward-word
  bindkey -M emacs '^[[1;5C' zsh-segment-forward-word
  bindkey -M emacs '^H'       zsh-segment-backward-kill-word
  bindkey -M emacs '^[[3;5~' zsh-segment-kill-word

  # 由 autosuggestions 暂时拼上灰色建议，再按实际光标位置截取。
  if (( ${+ZSH_AUTOSUGGEST_PARTIAL_ACCEPT_WIDGETS} )) &&
      (( ! ${ZSH_AUTOSUGGEST_PARTIAL_ACCEPT_WIDGETS[(I)zsh-segment-forward-word]} )); then
    ZSH_AUTOSUGGEST_PARTIAL_ACCEPT_WIDGETS+=(zsh-segment-forward-word)
  fi
  autoload -Uz add-zle-hook-widget
  add-zle-hook-widget line-finish _zsh_segment_forget
}
