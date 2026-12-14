# Changelog

## [Unreleased]
### Added
- `NodeQueries.heredoc_end`: where the heredoc bodies a node opens end.

### Fixed
- `EditSet#remove_lines` takes the heredoc bodies a statement opens. They
  sit below the statement, outside its location, and were left behind as
  code: `foo(<<~EOS)` removed left `body` and `EOS` as method calls.
- `EditSet#remove_list_element` on the last element of a multi-line list
  removes its lines and the comma before it, keeping the comment on the
  previous element's line. It deleted that comment and moved the removed
  element's own comment onto the previous element.
- `EditSet#remove_list_elements` removing every element also takes a
  trailing comma: `f(a, b,)` became `f(,)`.

## [0.5.0] - 2026-12-14
### Fixed
- `Diff.unified` merges hunks whose changes are six lines apart (their
  context meets), and starts an empty side at line 0 (`@@ -0,0 +1,2 @@`
  when creating a file), as `diff -u` does.
- `Rewriter.apply` applies several inserts at one offset in the order they
  were recorded, ahead of a replacement starting there; before, their order
  depended on an unstable sort. Sets that start at the same offset are
  taken in the order given.
- `EditSet#remove_list_elements` removes each run of adjacent elements with
  its own edit instead of rewriting the whole list, so the remaining
  elements keep their formatting and comments; with no elements it records
  nothing.
- `EditSet#remove_list_element` and `#remove_list_elements` take the comma
  after an element in the middle of a list, keeping a comment on the line
  before it, and raise `ArgumentError` for an element not in the list.
- `EditSet` raises `ArgumentError` for a range without integer ends
  (`1..`, `..1`) instead of `NoMethodError`.
- `NodeQueries.message_through_arguments` covers a block argument without
  parentheses (`foo a, &b`), the value of an index assignment
  (`r[1] = 2`), and `r.(a)`.
- `NodeQueries.find_pair` accepts a symbol name.
- `Rewriter.apply` (and `Document#rewrite`) raises
  `Encoding::CompatibilityError` when the edits would leave bytes that are
  not valid in the source's encoding, such as "é" inserted into US-ASCII
  source or an edit that splits a multibyte character. Before, it returned
  a string with invalid bytes. A source that was invalid already is left
  alone.
- `Document#line` returns an empty string for 0 and negative numbers
  instead of counting from the end.

## [0.5.0] - 2026-12-14
- First release, extracted from durable-ruby-upgrade-helper: `Edit`,
  `EditSet` (that gem's `Correction`, plus `rename_key`,
  `remove_list_element`, and `remove_list_elements`), `Rewriter` (its
  `Corrector`, taking edit sets instead of offenses), `Erb`, `Diff`,
  `NodeQueries`, and `Document` (the parsing half of its `SourceFile`).
