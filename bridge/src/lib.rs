//! Bounded layout for the native diagram reader. A refusal leaves the input
//! available to display as code and never returns a partial diagram.
use rune_mermaid::{DiagramStyle, try_render_svg_bare};
use std::{panic::catch_unwind, ptr, slice, str};

mod code;

const MAX_SOURCE: usize = 16_384;
const MAX_SVG: usize = 2_097_152;

/// Returns the number of bytes written, without a trailing NUL, or zero.
///
/// # Safety
/// `source` must point to `len` readable bytes and `out` to `capacity` writable
/// bytes. These regions must be disjoint and valid until the call returns.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn mermaid_kit_svg(
    source: *const u8,
    len: usize,
    width: f32,
    dark: u8,
    out: *mut u8,
    capacity: usize,
) -> usize {
    if source.is_null()
        || out.is_null()
        || !(1..=MAX_SOURCE).contains(&len)
        || !(160.0..=2_048.0).contains(&width)
        || dark > 1
        || capacity == 0
    {
        return 0;
    }
    // SAFETY: the caller keeps the source available for the duration of layout.
    let input = unsafe { slice::from_raw_parts(source, len) };
    let Ok(text) = str::from_utf8(input) else {
        return 0;
    };
    let Ok(Ok(svg)) = catch_unwind(|| {
        let mut style = DiagramStyle::neutral(dark == 1).max_items(400);
        style.max_width = width;
        try_render_svg_bare(text, &style)
    }) else {
        return 0;
    };
    if svg.len() > capacity.min(MAX_SVG) {
        return 0;
    }
    // SAFETY: capacity was checked and the renderer owns the SVG allocation.
    unsafe { ptr::copy_nonoverlapping(svg.as_ptr(), out, svg.len()) };
    svg.len()
}

#[cfg(test)]
mod tests;
