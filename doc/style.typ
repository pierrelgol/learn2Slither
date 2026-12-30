#let accent = rgb("#1f5fd0")
#let soft = rgb("#f3f6fb")
#let muted = rgb("#5b6577")
#let snippet(path, from, to) = {
  let text = read(path)
  let first = text.position(from)
  assert(first != none, message: "missing start: " + from)
  let rest = text.slice(first)
  let end = rest.position(to)
  assert(end != none, message: "missing end: " + to)
  let code = text.slice(0, first).split("\n").last() + rest.slice(0, end + to.len())
  let lines = code.split("\n")
  let margin = lines.first().len() - lines.first().trim(at: start).len()
  raw(lines.map(line => line.slice(calc.min(margin, line.len()))).join("\n"), lang: "zig", block: true)
}
#let sh(body) = block(width: 100%, fill: rgb("#10141d"), inset: 8pt, radius: 3pt, breakable: false, text(fill: rgb("#e8ecf4"), size: 8pt, raw(body, block: true)))
#let setup(title, subtitle, base: 11pt, code: 8.5pt, code-breaks: false, table-breaks: false, body) = {
  set document(title: title)
  set page(paper: "a4", margin: (x: 2.1cm, top: 2cm, bottom: 1.9cm), numbering: "1 / 1", header: context if here().page() > 1 { text(size: 8pt, fill: muted)[learn2Slither #h(1fr) #title] })
  set text(font: "Libertinus Serif", size: base)
  set par(justify: true, leading: 0.62em, spacing: 0.95em)
  show heading.where(level: 1): it => block(above: 1.3em, below: 0.7em, text(size: 15pt, fill: accent, it))
  show heading.where(level: 2): it => block(above: 1.1em, below: 0.6em, text(size: 11.5pt, it))
  show raw.where(block: true): set text(size: code)
  show raw.where(block: true, lang: "zig"): it => block(width: 100%, fill: soft, inset: 8pt, radius: 3pt, breakable: code-breaks, it)
  show raw.where(block: false): set text(size: 9pt)
  show figure.caption: set text(size: 9pt, fill: muted)
  set table(stroke: (x, y) => if y == 0 { (bottom: 0.8pt + accent) } else { (bottom: 0.4pt + rgb("#d8dee9")) }, inset: (x: 6pt, y: 4.5pt))
  show table: it => block(breakable: table-breaks, text(size: 9pt, it))
  set heading(numbering: "1.1")
  block(below: 1.2em)[#text(size: 24pt, weight: "bold", title) \ #v(2pt) #text(size: 12pt, fill: muted, subtitle)]
  body
}
