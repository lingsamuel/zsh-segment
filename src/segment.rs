use jieba_rs::Jieba;
use std::ops::Range;

/// Jieba 按不带附加标记的文本查词，再把边界映射回原始 ZLE 字符位置。
/// 零宽标记跟随前面的字，若原生词本身以标记开头则仍保留这个词。
pub fn words(jieba: &Jieba, mask: &str) -> Vec<Range<usize>> {
    if !mask.contains('+') {
        return split_words(jieba, mask);
    }
    let mut plain = String::with_capacity(mask.len());
    let mut positions = Vec::new();
    for (index, c) in mask.chars().enumerate() {
        if c == '+' && !plain.is_empty() && !plain.ends_with('\0') {
            continue;
        }
        positions.push(index);
        plain.push(if c == '+' { '.' } else { c });
    }
    positions.push(mask.chars().count());
    let mut words = split_words(jieba, &plain);
    for word in &mut words {
        *word = positions[word.start]..positions[word.end];
    }
    words
}

/// NUL 和点分别是 Zsh 按 WORDCHARS 判定的分隔符、非汉字词字符。
/// 一次给出所有词的首尾，让 ZLE 连续移动时不必反复匹配多字节字符串。
fn split_words(jieba: &Jieba, mask: &str) -> Vec<Range<usize>> {
    let mut words = Vec::new();
    let mut offset = 0;
    for mut word in mask.split('\0') {
        while !word.is_empty() {
            let dots = word.starts_with('.');
            let end = word.find(|c| (c == '.') != dots).unwrap_or(word.len());
            let (run, tail) = word.split_at(end);
            if dots {
                words.push(offset..offset + run.len());
                offset += run.len();
            } else {
                // 只把连续汉字交给 Jieba。start / end 和 ZLE 都用字符偏移。
                for token in jieba.cut(run, true) {
                    words.push(offset + token.start..offset + token.end);
                }
                offset += run.chars().count();
            }
            word = tail;
        }
        offset += 1; // 词间的分隔符
    }
    words
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::LazyLock;

    static JIEBA: LazyLock<Jieba> = LazyLock::new(Jieba::new);

    #[test]
    fn words_and_script_transitions() {
        assert_eq!(
            words(&JIEBA, "修复...中文分词问题"),
            [0..2, 2..5, 5..7, 7..9, 9..11]
        );
        assert_eq!(words(&JIEBA, "数据库连接超时"), [0..3, 3..5, 5..7]);
        assert_eq!(words(&JIEBA, "...中文..."), [0..3, 3..5, 5..8]);
    }

    #[test]
    fn leave_native_boundaries_untouched() {
        assert!(words(&JIEBA, "\0\0").is_empty());
        assert_eq!(words(&JIEBA, "...\0....\0\0.."), [0..3, 4..8, 10..12]);
        assert_eq!(words(&JIEBA, "\0\0中文\0...\0分词\0"), [2..4, 5..8, 9..11]);
        assert_eq!(
            words(&JIEBA, "...\0\0中文分词\0\0...测试"),
            [0..3, 5..7, 7..9, 11..14, 14..16]
        );
    }

    #[test]
    fn offsets_count_characters_not_utf8_bytes() {
        assert_eq!(words(&JIEBA, "𠀀...中文分词"), [0..1, 1..4, 4..6, 6..8]);
    }

    #[test]
    fn zero_width_marks_stay_with_the_base_character() {
        assert_eq!(words(&JIEBA, "中+文++分词+..."), [0..5, 5..8, 8..11]);
        assert_eq!(words(&JIEBA, "\0+\0中文+"), [1..2, 3..6]);
    }
}
