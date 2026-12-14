# frozen_string_literal: true

require "prism"
require_relative "durable_ruby_code_edit/version"

# Source-level edits to Ruby code and ERB templates, built on Prism. Edits
# are byte-offset replacements, so formatting and comments outside the
# changed code stay as they were.
#
# @example Rename a method call
#   doc = DurableRubyCodeEdit::Document.new("user.update_attributes(name: 'x')\n")
#   call = doc.each_node.find { |n| n.is_a?(Prism::CallNode) && n.name == :update_attributes }
#   doc.rewrite { |edits| edits.replace(call.message_loc, "update") }
#   # => "user.update(name: 'x')\n"
module DurableRubyCodeEdit
  autoload :Edit,         "#{__dir__}/durable_ruby_code_edit/edit"
  autoload :EditSet,      "#{__dir__}/durable_ruby_code_edit/edit_set"
  autoload :Rewriter,     "#{__dir__}/durable_ruby_code_edit/rewriter"
  autoload :Erb,          "#{__dir__}/durable_ruby_code_edit/erb"
  autoload :Diff,         "#{__dir__}/durable_ruby_code_edit/diff"
  autoload :NodeQueries,  "#{__dir__}/durable_ruby_code_edit/node_queries"
  autoload :Document,     "#{__dir__}/durable_ruby_code_edit/document"
end
