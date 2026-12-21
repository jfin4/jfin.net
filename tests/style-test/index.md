---
title: Style test page
date: 2026-12-12
updated: 2026-12-14
---

This page exercises the side notes and the rest of the style sheet. On a wide screen each note should sit in the right margin, level with its reference. On a narrow screen the notes should be a numbered list at the end.[^plain]

## Adjacent notes

These two references are on the same line,[^adj1] or very nearly,[^adj2] so the second note must sit just below the first instead of on top of it. The paragraph carries on for a little while so that there is some ordinary text beside the notes, as there would be in a real entry.

## A very long note

This reference has a very long note.[^long] The notes that follow must be pushed down by it.

This paragraph is short, and has its own note.[^pushed]

So does this one.[^pushed2] By now the notes are probably running well below their references, and they should catch up again further down the page.

## A figure beside a long note

![The caption belongs here, directly below the figure, at every width.](img.svg){alt="A line rising unevenly from left to right."}

Some text after the figure. It is here to give the margin room to recover, so that the next note can line up with its reference again. If the earlier notes have finished by this point, nothing should be pushing on the next one.

Here is another paragraph of plain text with no notes at all. Text like this makes up most of a real entry, and the margin beside it should simply be empty.

And one more, for good measure. The margin should still be empty here, or nearly so, and the column of text should not have changed its width or position anywhere on the page.

## A note with several blocks

This note has two paragraphs, a list, and some code.[^blocks] All of it should appear in the margin, at a smaller size, without spilling out of the side.

| Width  | Notes appear         |
|--------|----------------------|
| wide   | in the right margin  |
| narrow | at the end           |

: The caption belongs here, directly above the table.

This code block has one long line, which should scroll inside the block:

```
a_function_with_a_long_name(first_argument, second_argument, third_argument, fourth_argument, fifth_argument)
```

More plain text, so that the note with several blocks has finished before the last section begins. The lines go by, the margin empties, and the reader moves on to the end of the page.

## Heading level two

Some text under a level two heading.

### Heading level three

Some text under a level three heading, with a list:

- first item
- second item
    - nested item
    - another nested item
- third item

+----------+---------------------+---------------------+
| Station  | Rainfall            | Temperature         |
|          +----------+----------+----------+----------+
|          | Spring   | Autumn   | Spring   | Autumn   |
+==========+==========+==========+==========+==========+
| Dublin   | 160      | 220      | 9        | 11       |
+----------+----------+----------+----------+----------+
| Galway   | 240      | 360      | 9        | 11       |
+----------+----------+----------+----------+----------+
| Cork     | 250      | 340      | 10       | 12       |
+----------+----------+----------+----------+----------+

: A grid table with merged header cells.

---- ----
a    b
c    d
---- ----

## A wide table

| one column | two column | three column | four column | five column | six |
|------------|------------|--------------|-------------|-------------|-----|
| aaaaaaaaaaaaaaaaaaaa | bbbbbbbbbbbbbbbbbbbbbbb | cccccccccccccccccccc | dddddddddddddddddd | eeeeeeeeeeeeeee | f |

## Small things

*Italic*, **bold**, `inline code`, and a dir tree:

```
├── content/
└── drafts/
```

## Greek and math

Greek: α β γ δ ε θ λ μ π σ φ ω, Γ Δ Θ Λ Π Σ Φ Ω. Math: x² + y² ≤ z², a ≠ b,
±1, √2, ∞, ∑, ∫, ∂, ≈, →, ⇒, x ∈ A ∪ B ⊂ C, ∀x ∃y, ℝ, ℕ. *Italic: α ≤ β.*
**Bold: α ≤ β.** Inline code with a symbol: `x <- 1 # ≤`.

## A note near the end

The last note is long and sits on the last line of the entry, so it may run down past the footer.[^end]

[^plain]: An ordinary note.
[^adj1]: The first of two adjacent notes. It is long enough to take up several lines in the margin.
[^adj2]: The second adjacent note. It should start just below the first.
[^long]: This note goes on for a long time. It is the kind of note that perhaps should have been a paragraph, or an entry of its own, but the author could not resist. It describes one thing, then a second thing that is loosely related to the first, and then returns to the first thing to add a detail that was forgotten. It mentions a book. It mentions another book that disagrees with the first book. It concedes that both books have a point. It then wonders whether anyone is still reading, decides that somebody might be, and continues for their benefit. Finally, having run out of things to say, it stops.
[^pushed]: This note should be pushed down by the long one.
[^pushed2]: And this note should be pushed down by that one.
[^blocks]: The first paragraph of the note.

    The second paragraph, followed by a list:

    - one item
    - another item

    ```
    some_code(with, a, fairly, long, line)
    ```
[^end]: This note starts at the very end of the entry. It is long enough to run past the bottom of the article and down alongside the footer, which is an accepted limitation. What matters is that it stays readable, that nothing covers it, and that the page can still be scrolled far enough to see all of it.
