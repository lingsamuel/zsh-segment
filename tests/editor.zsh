# 用 vared 跑真实 ZLE。测试文本不作为 shell 命令执行。
unset HISTFILE
bindkey -e
bindkey '^[[3~' delete-char
WORDCHARS=$TEST_WORDCHARS

if [[ -n $TEST_SUGGEST_PLUGIN ]]; then
  source "$TEST_SUGGEST_PLUGIN"
fi
source "$TEST_PLUGIN/zsh-segment.plugin.zsh"
if [[ -n $TEST_SUGGEST_PLUGIN ]]; then
  _zsh_autosuggest_bind_widgets
fi

_test_load() {
  BUFFER=$TEST_LEFT$TEST_RIGHT
  CURSOR=$#TEST_LEFT
  POSTDISPLAY=$TEST_SUGGESTION
  CUTBUFFER=''
}

_test_finish() {
  # 使用独立的结果文件，避免终端重绘或换行转换干扰断言。
  printf '%s\0' "$LBUFFER" "$RBUFFER" "$CUTBUFFER" "$POSTDISPLAY" > "$HOME/result"
  zle .accept-line
}

zle -N _test_load
zle -N _test_finish
bindkey '^X^I' _test_load
bindkey '^X^R' _test_finish
bindkey '^X^U' undo

if [[ -n $TEST_BENCH ]]; then
  source ./tests/bench.zsh
fi

line=''
vared -p 'ZLE-READY> ' line
# 行结束时应释放用户输入和对应词界。
[[ -z $_zsh_segment_text && $#_zsh_segment_starts == 0 && $#_zsh_segment_ends == 0 ]]
