# 统一汉字、兼容汉字及扩展区。用同一范围检测输入和生成请求。
typeset -g _zsh_segment_han=$'〇\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff\U00020000-\U0002ee5f\U0002f800-\U0002fa1f\U00030000-\U0003347f'
typeset -ga _zsh_segment_starts _zsh_segment_ends

# 只保存当前编辑行的词界，提交或取消时释放原文。
_zsh_segment_forget() {
  unset _zsh_segment_text _zsh_segment_wordchars
  _zsh_segment_starts=()
  _zsh_segment_ends=()
}

# 首次使用或旧进程退出时启动。多个 shell 竞争启动由服务的目录锁裁决。
_zsh_segment_connect() {
  local dir=${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}}/zsh-segment
  local socket=$dir/v1.sock binary=$_zsh_segment_root/target/release/zsh-segment
  local -i attempt
  for (( attempt=0; attempt<=100; attempt++ )); do
    # zselect 的等待单位为百分之一秒。已有进程直接连接，冷启动最多等一秒。
    if (( attempt )); then zselect -t 1; fi
    if [[ -S $socket && -O $socket && ! -L $socket ]] && zsocket "$socket" 2>/dev/null; then
      return 0
    fi
    if (( ! attempt )); then
      [[ -x $binary ]] || return 1
      ( builtin cd -q / && exec -c "$binary" serve "$dir" ) </dev/null >/dev/null 2>&1 &!
    fi
  done
  return 1
}

# 每个字符占一个位置，只有汉字保留原样。用 NUL 标识分隔符，
# 以免与用户加入 WORDCHARS 的空格或标点冲突。
_zsh_segment_lookup() {
  setopt extendedglob
  local text=$1 separator=$'\0' REPLY MATCH MBEGIN MEND
  local -a reply
  zmodload zsh/net/socket zsh/system zsh/zselect || return 1
  # 按字符数组处理，避免长行反复查找 UTF-8 偏移。用显示宽度区分
  # 零宽附加标记 (+) 和其他词字符 (.)，不能在汉字与异体选择符之间切开。
  local -a chars=( "${(@s::)text}" )
  local -a markers=('+' '.')
  chars=( "${(@)chars/#[^[:WORD:]]/$separator}" )
  chars=( "${(@)chars/(#m)[^${~separator}${~_zsh_segment_han}]/${markers[1+(${(m)#MATCH}!=0)]}}" )
  chars+=( $'\n' )
  _zsh_segment_connect || return 1
  local -i fd=$REPLY i
  local chunk response=''
  {
    # 长粘贴可能超过套接字发送缓冲区，分批等待可写，避免对端停顿卡住 ZLE。
    for (( i=1; i<=$#chars; i+=4096 )); do
      zselect -t 15 -w $fd || return 1
      syswrite -o $fd "${(j::)chars[i,i+4095]}" || return 1
    done
    # Unix 流式套接字的单次读取可能只有半条响应。
    while [[ $response != *$'\n' ]]; do
      sysread -t 0.15 -i $fd -s 8192 chunk || return 1
      response+=$chunk
    done
  } always {
    exec {fd}>&-
  }

  response=${response%$'\n'}
  [[ $response != *[^0-9:\ ]* ]] || return 1
  local -a fields=( "${(@s.:.)response}" )
  [[ $#fields == 3 && $fields[1] == ${#text} ]] || return 1
  local -a starts=( ${(s: :)fields[2]} ) ends=( ${(s: :)fields[3]} )
  (( $#starts && $#starts == $#ends )) || return 1
  _zsh_segment_starts=( "$starts[@]" )
  _zsh_segment_ends=( "$ends[@]" )
  _zsh_segment_text=$text
  _zsh_segment_wordchars=$WORDCHARS
}
