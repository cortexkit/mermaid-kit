use super::*;

const CHART: &[u8] = b"flowchart TD\n A[Inbox] --> B[Archive]";
const SENTINEL: u8 = 0xa5;

fn render(input: &[u8], width: f32, dark: u8, capacity: usize) -> Vec<u8> {
    let mut buffer = vec![SENTINEL; capacity + 1];
    // SAFETY: disjoint slices, with an extra byte past the declared capacity.
    let count = unsafe {
        mermaid_kit_svg(
            input.as_ptr(),
            input.len(),
            width,
            dark,
            buffer.as_mut_ptr(),
            capacity,
        )
    };
    assert!(count <= capacity);
    assert!(buffer[count..].iter().all(|&b| b == SENTINEL));
    buffer.truncate(count);
    buffer
}

#[test]
fn exact_fit_writes_only_the_diagram() {
    let light = render(CHART, 346.0, 0, MAX_SVG);
    let svg = str::from_utf8(&light).unwrap();
    assert!(svg.contains("<svg") && svg.contains("Inbox") && svg.contains("Archive"));
    assert!(svg.trim_end().ends_with("</svg>"));
    let dark = render(CHART, 346.0, 1, MAX_SVG);
    assert!(!dark.is_empty());
    assert_ne!(light, dark);
    assert_eq!(render(CHART, 346.0, 0, light.len()), light);
    assert!(render(CHART, 346.0, 0, light.len() - 1).is_empty());
    assert!(render(CHART, 346.0, 0, 0).is_empty());
}

#[test]
fn malformed_or_unsupported_input_never_leaves_a_partial_drawing() {
    for input in [b"".as_slice(), b"\xff", b"unsupportedDiagram\n A --> B"] {
        assert!(render(input, 346.0, 0, MAX_SVG).is_empty());
    }
    let mut padded = CHART.to_vec();
    padded.resize(MAX_SOURCE, b' ');
    assert!(!render(&padded, 346.0, 0, MAX_SVG).is_empty());
    padded.push(b' ');
    assert!(render(&padded, 346.0, 0, MAX_SVG).is_empty());
    for width in [159.0, 2049.0, f32::NAN, f32::INFINITY, f32::NEG_INFINITY] {
        assert!(render(CHART, width, 0, MAX_SVG).is_empty());
    }
    for width in [160.0, 2048.0] {
        assert!(!render(CHART, width, 0, MAX_SVG).is_empty());
    }
    assert!(render(CHART, 346.0, 2, MAX_SVG).is_empty());
}

#[test]
fn chart_over_the_item_limit_is_refused_even_below_the_byte_limit() {
    let mut input = String::from("flowchart TD\n");
    for i in 1..=450 {
        input.push_str(&format!(" N0 --> N{i}\n"));
    }
    assert!(input.len() < MAX_SOURCE);
    assert!(render(input.as_bytes(), 346.0, 0, MAX_SVG).is_empty());
}
