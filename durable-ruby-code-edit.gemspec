# frozen_string_literal: true

require_relative "lib/durable_ruby_code_edit/version"

Gem::Specification.new do |spec|
  spec.name = "durable-ruby-code-edit"
  spec.version = DurableRubyCodeEdit::VERSION
  spec.authors = ["Durable Programming, LLC"]
  spec.email = ["commercial@durableprogramming.com"]

  spec.summary = "Source-level edits to Ruby code and ERB templates, built on Prism"
  spec.description = <<~DESC
    Byte-offset edits to Ruby source and ERB templates, targeted with Prism
    nodes: replace, remove, insert, delete whole lines, rename hash keys, and
    remove list elements with their commas. Edit sets apply all-or-nothing and
    overlapping sets are skipped, so formatting and comments outside the
    changed code stay as they were. Includes an offset-preserving ERB-to-Ruby
    transform and a small unified diff.
  DESC
  spec.homepage = "https://github.com/durable-oss/durable-ruby-code-edit"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["documentation_uri"] = "https://rubydoc.info/gems/durable-ruby-code-edit"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*.rb", "LICENSE.txt", "README.md", "CHANGELOG.md"]
  spec.require_paths = ["lib"]

  # Tested in CI against the oldest and newest versions in this range.
  spec.add_dependency "prism", ">= 1.0", "< 3"
end
