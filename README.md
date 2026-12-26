# MermaidKit

Draws Mermaid diagrams in Alfonso for iPhone. The layout comes from the Rune Mermaid renderer that Alfonso Desktop uses, built as a static library. A Swift package draws its output natively with Core Graphics and Core Text.

`MermaidDiagram.make(source:width:dark:)` returns a diagram to measure and draw, or nil when it cannot draw the source exactly. The app then shows the source as code.

`CodeColors.parts(of:language:)` says which parts of a piece of code have a color. It uses Rune's highlighter, the one that Alfonso draws code with on every device; the app chooses the colors.
