# 在已排序的字符位置里查找第 count 个匹配项。向左总是找词首，
# 向右移动找下一个词首，向右剪切则找下一个词尾，保留词后分隔符。
_zsh_segment_target() {
  local action=$1
  local -i count=${NUMERIC:-1} backward=0
  [[ $action == backward-* ]] && backward=1
  if (( count < 0 )); then
    (( backward = !backward, count = -count ))
  fi

  local -i next=$((CURSOR+1)) prev=$((CURSOR-1))
  if (( backward )); then
    REPLY=0
    if (( prev >= 0 )); then
      REPLY=${_zsh_segment_starts[(Rn:count:)<0-$prev>]:-0}
    fi
  elif [[ $action == *kill* ]]; then
    REPLY=${_zsh_segment_ends[(rn:count:)<$next->]:-$2}
  else
    REPLY=${_zsh_segment_starts[(rn:count:)<$next->]:-$2}
  fi
}

# 纯英文直接使用内置动作。若服务故障，用原生移动查看剪切范围，
# 只拦截可能误删整段中文的操作，英文参数仍可编辑。
_zsh_segment_native() {
  local action=$1
  if [[ $2 == unavailable && $action == *kill* ]]; then
    local -i start=$CURSOR count=${NUMERIC:-1}
    [[ $action == backward-* ]] && (( count = -count ))
    if (( count < 0 )); then
      zle .backward-word -n $((-count))
    else
      zle .emacs-forward-word -n $count
    fi
    local -i end=$CURSOR
    CURSOR=$start
    local -i first=$((start < end ? start+1 : end+1)) last=$((start < end ? end : start))
    if [[ $BUFFER[first,last] == *[${~_zsh_segment_han}]* ]]; then
      zle -M 'zsh-segment 分词不可用，已保留原文'
      return 1
    fi
  fi
  zle ".$action"
  if [[ $action == *kill* ]]; then zle -f kill; fi
}

_zsh_segment_edit() {
  emulate -L zsh
  local action=${WIDGET##*zsh-segment-} text=$BUFFER REPLY
  (( ${NUMERIC:-1} )) || return 0
  if [[ -z $text || $_zsh_segment_text != "$text" || $_zsh_segment_wordchars != "$WORDCHARS" ]]; then
    if [[ $text != *[${~_zsh_segment_han}]* ]]; then
      _zsh_segment_native "$action"
      return
    fi
    if ! _zsh_segment_lookup "$text"; then
      _zsh_segment_native "$action" unavailable
      return
    fi
  fi

  _zsh_segment_target "$action" "$#text"
  if [[ $action != *kill* ]]; then
    CURSOR=$REPLY
    return 0
  fi

  # 交给内置动作维护剪切环、方向和撤销。临时借用 MARK 后恢复其相对位置。
  local -i old_mark=$MARK removed=$(( REPLY > CURSOR ? REPLY-CURSOR : CURSOR-REPLY ))
  (( removed )) || return 0
  MARK=$REPLY
  zle .kill-region
  zle -f kill
  if (( old_mark > CURSOR )); then
    old_mark=$(( old_mark - removed > CURSOR ? old_mark - removed : CURSOR ))
  fi
  MARK=$old_mark
}
