# durable-ruby-code-edit

* https://github.com/durable-oss/durable-ruby-code-edit
* https://rubydoc.info/gems/durable-ruby-code-edit

Source-level edits to Ruby code and ERB templates, built on
[Prism](https://github.com/ruby/prism). You find nodes in the parse tree and
replace, remove, or insert text at their byte offsets. Everything outside the
edited bytes stays as it was, comments and formatting included. Nothing is
re-printed from the tree.

It was extracted from
[durable-ruby-upgrade-helper](https://github.com/durable-oss/durable-ruby-upgrade-helper),
whose rules use it to rewrite deprecated code.

## Installation

```bash
gem install durable-ruby-code-edit
```

Or in a Gemfile:

```ruby
gem "durable-ruby-code-edit"
```

It needs Ruby 3.1 or later and the `prism` gem (1.x or 2.x), which Ruby 3.3
and later bundle.

## Usage

```ruby
require "durable_ruby_code_edit"

doc = DurableRubyCodeEdit::Document.new(<<~RUBY)
  user.update_attributes(name: "x") # keep this comment
RUBY

call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :update_attributes }
doc.rewrite { |edits| edits.replace(call.message_loc, "update") }
# => "user.update(name: \"x\") # keep this comment\n"
```

### Edit sets

An `EditSet` collects edits that belong together. Targets are Prism nodes,
Prism locations, or byte ranges.

| Method | What it does |
| --- | --- |
| `replace(target, text)` | Replaces the target's bytes with `text` |
| `remove(target)` | Deletes the target |
| `insert_before(target, text)`, `insert_after(target, text)` | Inserts next to the target |
| `remove_lines(target)` | Deletes the target's whole lines when only whitespace or a comment shares them; otherwise just the target |
| `rename_key(pair, name)` | Renames a hash key and keeps its style (`a:`, `:a =>`, `"a":`, `"a" =>`) |
| `remove_list_element(list, element)` | Removes an argument, pair, or array element with its comma |
| `remove_list_elements(list, elements)` | Same, for several elements of one list |

`Rewriter.apply(source, edit_sets)` applies several sets to one source. Each
set is applied whole or not at all. When two sets overlap, the one that
starts first wins and the other is skipped; between sets that start at the
same offset, the one given first wins. Inserts at one offset land in the
order they were recorded. The return value is the new
source and the sets that were applied, so a caller can reparse and retry the
rest:

```ruby
source = "a = 1\n"
first = DurableRubyCodeEdit::EditSet.new(source)
first.replace(0...1, "b")
second = DurableRubyCodeEdit::EditSet.new(source)
second.replace(0...5, "c = 2")

new_source, applied = DurableRubyCodeEdit::Rewriter.apply(source, [first, second])
new_source # => "b = 1\n"
applied    # => [first]
```

Offsets are byte offsets, as Prism reports them, so multibyte source edits
correctly. If the edits would leave bytes that are not valid in the
source's encoding (inserting "é" into US-ASCII source, or splitting a
multibyte character), `apply` raises `Encoding::CompatibilityError`.

### ERB templates

A `Document` whose path ends in `.erb` is parsed as a template.
`Erb.to_ruby` blanks out the template text and keeps the Ruby inside the
tags at the same byte offsets. Edits built from that tree then apply to the
template itself:

```ruby
doc = DurableRubyCodeEdit::Document.new(<<~ERB, path: "show.html.erb")
  <p><%= post.created_at.to_s(:short) %></p>
ERB
call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :to_s }
doc.rewrite { |edits| edits.replace(call.message_loc, "to_fs") }
# => "<p><%= post.created_at.to_fs(:short) %></p>\n"
```

ERB and `.builder` files count as templates, where a top-level `yield` is
legal. Subclass `Document` and override `erb?` to treat more files as ERB.

### Node queries

`NodeQueries` answers common questions about Prism nodes: `arguments`,
`positional_arguments`, `keyword_hash`, `options_hash`, `pairs`, `key_name`,
`find_pair`, `symbol?`, `constant_name`, `call_chain`, and
`message_through_arguments` (the byte range to replace when rewriting
`recv.foo(a)` to `recv.bar(b)`). Call them on the module, or include it to
get them as private methods.

```ruby
q = DurableRubyCodeEdit::NodeQueries
call = DurableRubyCodeEdit::Document.new("Rails.application.config.x = 1\n").ast.statements.body.first
q.call_chain(call) # => ["Rails", "application", "config", "x="]
```

### Previewing changes

`Diff.unified(old_text, new_text, path:)` returns a unified diff with three
lines of context, or an empty string when nothing changed.

## Development

```bash
bundle install
bundle exec rake          # RuboCop, audit, tests with coverage, doc check
bundle exec rake test
```

With [devenv](https://devenv.sh), `direnv allow` sets up Ruby.

## License

MIT. See [LICENSE.txt](LICENSE.txt).
