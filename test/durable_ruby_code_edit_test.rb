# frozen_string_literal: true

# The gem's entry point, and the examples in the README and the module
# documentation, which should keep working as written.
class DurableRubyCodeEditTest < Minitest::Test
  include DurableRubyCodeEdit

  def test_version
    assert_match(/\A\d+\.\d+\.\d+\z/, VERSION)
  end

  def test_every_constant_loads
    %i[Edit EditSet Rewriter Erb Diff NodeQueries Document].each do |name|
      assert DurableRubyCodeEdit.const_get(name), name
    end
  end

  def test_the_gemspec_matches
    spec = Gem::Specification.load(File.expand_path("../durable-ruby-code-edit.gemspec", __dir__))
    assert_equal VERSION, spec.version.to_s
    assert_includes spec.files, "lib/durable_ruby_code_edit.rb"
    lib_files = Dir.chdir(File.expand_path("..", __dir__)) { Dir["lib/**/*.rb"] }
    assert_empty lib_files - spec.files
  end

  def test_the_changelog_has_an_entry_for_the_version
    changelog = File.read(File.expand_path("../CHANGELOG.md", __dir__))
    assert_includes changelog, "## [#{VERSION}]"
  end

  def test_module_documentation_example
    doc = Document.new("user.update_attributes(name: 'x')\n")
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :update_attributes }
    assert_equal("user.update(name: 'x')\n", doc.rewrite { |edits| edits.replace(call.message_loc, "update") })
  end

  def test_readme_usage_example
    doc = Document.new(<<~RUBY)
      user.update_attributes(name: "x") # keep this comment
    RUBY
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :update_attributes }
    assert_equal("user.update(name: \"x\") # keep this comment\n",
                 doc.rewrite { |edits| edits.replace(call.message_loc, "update") })
  end

  def test_readme_rewriter_example
    source = "a = 1\n"
    first = EditSet.new(source)
    first.replace(0...1, "b")
    second = EditSet.new(source)
    second.replace(0...5, "c = 2")

    new_source, applied = Rewriter.apply(source, [first, second])
    assert_equal "b = 1\n", new_source
    assert_equal [first], applied
  end

  def test_readme_erb_example
    doc = Document.new(<<~ERB, path: "show.html.erb")
      <p><%= post.created_at.to_s(:short) %></p>
    ERB
    call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :to_s }
    assert_equal("<p><%= post.created_at.to_fs(:short) %></p>\n",
                 doc.rewrite { |edits| edits.replace(call.message_loc, "to_fs") })
  end

  def test_readme_node_queries_example
    call = Document.new("Rails.application.config.x = 1\n").ast.statements.body.first
    assert_equal %w[Rails application config x=], NodeQueries.call_chain(call)
  end

  # Every Ruby example in the README runs without raising.
  def test_readme_ruby_blocks_run
    readme = File.read(File.expand_path("../README.md", __dir__))
    blocks = readme.scan(/^```ruby\n(.*?)^```$/m).flatten.reject { |code| code.start_with?("gem ") }
    refute_empty blocks
    blocks.each do |code|
      Module.new.module_eval(code, "README.md")
    end
  end
end
