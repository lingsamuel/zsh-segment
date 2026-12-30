# 在同一编辑会话中计时。包括 ZLE widget 调度，不计终端重绘。
zmodload zsh/datetime
_test_bench() {
  local sample='git commit -m "检查数据库连接超时的问题，并修改配置文件" ' text suffix='，修复中文分词问题'
  local -i size i
  local -F 9 start
  local -a elapsed
  local kind

  for size in 24 128 512 2048; do
    while (( $#sample < size )); do sample+=$sample; done
    text=$sample[1,size-$#suffix-1]
    for kind in miss hit; do
      elapsed=()
      for ((i=0; i<=200; i++)); do
        if [[ $kind == miss ]]; then
          BUFFER="$(( i % 2 ))$text$suffix"
        fi
        CURSOR=$size
        start=$EPOCHREALTIME
        zle zsh-segment-backward-word -w
        elapsed+=( $(( (EPOCHREALTIME - start) * 1e6 )) )
        (( CURSOR == size - 2 )) || return 1
      done
      print -r -- "$size $kind $elapsed" >> "$HOME/times"
    done
  done
  BUFFER=''
  zle .accept-line
}
zle -N _test_bench
bindkey '^X^B' _test_bench
