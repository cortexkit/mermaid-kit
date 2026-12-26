#ifndef MERMAID_CORE_H
#define MERMAID_CORE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Input: UTF-8 bytes, 160–2048 pt width, dark = 0 or 1. Supply distinct
// buffers, valid for the duration of this call. No pointers are retained.
// Output: number of SVG bytes (no terminator), or zero with out unchanged.
size_t mermaid_kit_svg(const uint8_t *source, size_t len, float width, uint8_t dark,
                       uint8_t *out, size_t capacity);

// Input: UTF-8 code and the name of its language, as after a Markdown fence.
// Output: number of words written, or zero with out unchanged when the
// language isn't known, nothing in the code has a color, or out is too small.
// Each colored part is three words: where it starts and how long it is, in
// UTF-16 units, and its kind: 1 keyword or tag, 2 string, 3 number or constant,
// 4 name of a function, type, property or attribute, 5 comment, 6 added line,
// 7 removed line. Parts are in order and don't overlap.
size_t mermaid_kit_code_parts(const uint8_t *code, size_t len,
                              const uint8_t *language, size_t language_len,
                              uint32_t *out, size_t capacity);

#ifdef __cplusplus
}
#endif

#endif
