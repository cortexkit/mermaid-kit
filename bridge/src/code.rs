//! The colored parts of a piece of code, from the highlighter that Alfonso draws code
//! with on every device.
use rune_highlights::{Highlighter, Lang, Token};
use std::{panic::catch_unwind, slice, str};

const MAX_CODE: usize = 1 << 20;

/// The kind of a part, as the header numbers them. An app has one color for each.
fn kind(token: Token) -> u32 {
    let name = token.name();
    match name.split('.').next().unwrap_or(name) {
        // An operator is a sign, not a word.
        "keyword" if name != "keyword.operator" => 1,
        "tag" | "preproc" => 1,
        "string" | "link_uri" => 2,
        "number" | "boolean" | "constant" | "enum" | "variant" => 3,
        "function" | "constructor" | "type" | "attribute" | "property" | "selector" | "title"
        | "namespace" => 4,
        "comment" => 5,
        "diff" if name == "diff.plus" => 6,
        "diff" => 7,
        _ => 0,
    }
}

fn parts(code: &str, language: &str) -> Vec<u32> {
    let Some(language) = Lang::from_name(language) else {
        return Vec::new();
    };
    let mut out: Vec<u32> = Vec::new();
    let (mut byte, mut unit) = (0, 0u32);
    let mut unit_at = |at: usize| {
        unit += code[byte..at].encode_utf16().count() as u32;
        byte = at;
        unit
    };
    for (range, token) in Highlighter::new().highlight(language, code) {
        let kind = kind(token);
        if kind == 0 {
            continue;
        }
        let (start, end) = (unit_at(range.start), unit_at(range.end));
        match out.as_mut_slice() {
            // Two words of one kind that touch are one part.
            [.., from, length, last] if *last == kind && *from + *length == start => {
                *length += end - start;
            }
            _ => out.extend([start, end - start, kind]),
        }
    }
    out
}

/// Returns the number of words written, or zero.
///
/// # Safety
/// `code` and `language` must point to `len` and `language_len` readable bytes and
/// `out` to `capacity` writable words. The output must not overlap the input, and all
/// must be valid until the call returns.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn mermaid_kit_code_parts(
    code: *const u8,
    len: usize,
    language: *const u8,
    language_len: usize,
    out: *mut u32,
    capacity: usize,
) -> usize {
    if code.is_null()
        || language.is_null()
        || out.is_null()
        || !(1..=MAX_CODE).contains(&len)
        || !(1..=64).contains(&language_len)
    {
        return 0;
    }
    // SAFETY: the caller keeps both available for the duration of the call.
    let (code, language) = unsafe {
        (
            slice::from_raw_parts(code, len),
            slice::from_raw_parts(language, language_len),
        )
    };
    let (Ok(code), Ok(language)) = (str::from_utf8(code), str::from_utf8(language)) else {
        return 0;
    };
    let Ok(parts) = catch_unwind(|| parts(code, language)) else {
        return 0;
    };
    if parts.len() > capacity {
        return 0;
    }
    // SAFETY: capacity was checked and the parts are an allocation of their own.
    unsafe { out.copy_from_nonoverlapping(parts.as_ptr(), parts.len()) };
    parts.len()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(code: &str, language: &str, capacity: usize) -> Vec<u32> {
        let mut out = vec![u32::MAX; capacity + 1];
        // SAFETY: disjoint slices, with an extra word past the declared capacity.
        let count = unsafe {
            mermaid_kit_code_parts(
                code.as_ptr(),
                code.len(),
                language.as_ptr(),
                language.len(),
                out.as_mut_ptr(),
                capacity,
            )
        };
        assert!(count <= capacity && count % 3 == 0);
        assert!(out[count..].iter().all(|word| *word == u32::MAX));
        out.truncate(count);
        out
    }

    /// The colored words of a code with their kinds.
    fn words(code: &str, language: &str) -> Vec<(String, u32)> {
        let units: Vec<u16> = code.encode_utf16().collect();
        read(code, language, 4_096)
            .chunks(3)
            .map(|part| {
                let range = part[0] as usize..(part[0] + part[1]) as usize;
                (String::from_utf16(&units[range]).unwrap(), part[2])
            })
            .collect()
    }

    #[test]
    fn words_get_the_kind_of_what_they_are() {
        let has = |words: &[(String, u32)], word: &str, kind: u32| {
            // A space beside a word may count to it: it has no color to show.
            assert!(
                words
                    .iter()
                    .any(|(text, of)| text.trim() == word && *of == kind),
                "{word} {kind}: {words:?}"
            );
        };
        let html = words("<section id=\"times\">\n  <h2>Walking times</h2>", "html");
        has(&html, "section", 1);
        has(&html, "id", 4);
        has(&html, "\"times\"", 2);
        assert!(!html.iter().any(|(text, _)| text.contains("Walking")));
        let swift = words("// A note\nfunc walk() -> Int { return 42 }", "Swift");
        has(&swift, "// A note", 5);
        has(&swift, "func", 1);
        has(&swift, "walk", 4);
        has(&swift, "42", 3);
        let diff = words("+new line\n-old line\n", "diff");
        assert!(
            diff.iter()
                .any(|(text, kind)| text.contains("new line") && *kind == 6),
            "{diff:?}"
        );
        assert!(
            diff.iter()
                .any(|(text, kind)| text.contains("old line") && *kind == 7),
            "{diff:?}"
        );
    }

    /// Text in an app is counted in UTF-16 units.
    #[test]
    fn places_count_as_an_app_counts_them() {
        let words = words(
            "let s = \"\u{1F43F} \u{e9}\"; // \u{1F43F}\nlet n = 7;",
            "rust",
        );
        assert!(
            words.contains(&("\"\u{1F43F} \u{e9}\"".into(), 2)),
            "{words:?}"
        );
        assert!(words.contains(&("// \u{1F43F}".into(), 5)), "{words:?}");
        assert!(words.contains(&("7".into(), 3)), "{words:?}");
    }

    #[test]
    fn nothing_is_written_when_the_code_has_no_colors() {
        for language in ["", "klingon", "text", "swift\0"] {
            assert!(read("let a = 1", language, 64).is_empty(), "{language}");
        }
        let whole = read("let a = 1", "swift", 64);
        assert_eq!(read("let a = 1", "swift", whole.len()), whole);
        assert!(read("let a = 1", "swift", whole.len() - 1).is_empty());
        let mut out = [0u32; 6];
        // SAFETY: the pointers are valid; only the bytes aren't text.
        let count = unsafe {
            mermaid_kit_code_parts(
                [0xffu8, 0x31].as_ptr(),
                2,
                b"rust".as_ptr(),
                4,
                out.as_mut_ptr(),
                6,
            )
        };
        assert_eq!(count, 0);
    }

    /// Whatever stands in the code: the parts are in order, inside it, and end between letters.
    #[test]
    fn every_language_takes_any_text() {
        let pieces = [
            "\"",
            "'",
            "/*",
            "*/",
            "<",
            ">",
            "`",
            "${",
            "}",
            "\\",
            "\n",
            "\u{1F43F}",
            "\u{0}",
            "let ",
            "0x",
            "#",
            "=",
            "\u{e9}",
        ];
        let mut seed = 7u32;
        for (language, _) in Lang::aliases() {
            for _ in 0..8 {
                let mut code = String::new();
                for _ in 0..60 {
                    seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                    code.push_str(pieces[(seed >> 16) as usize % pieces.len()]);
                }
                let units: Vec<u16> = code.encode_utf16().collect();
                let mut end = 0;
                for part in read(&code, language, 4_096).chunks(3) {
                    assert!(part[0] >= end && part[1] > 0 && (1..=7).contains(&part[2]));
                    end = part[0] + part[1];
                    assert!(String::from_utf16(&units[part[0] as usize..end as usize]).is_ok());
                }
                assert!(end as usize <= units.len());
            }
        }
    }
}
