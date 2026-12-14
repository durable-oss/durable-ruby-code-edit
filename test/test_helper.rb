# frozen_string_literal: true

if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    add_filter "/test/"
    enable_coverage :branch
    minimum_coverage line: Integer(ENV.fetch("COVERAGE_MIN", 0)), branch: Integer(ENV.fetch("COVERAGE_BRANCH_MIN", 0))
  end
end

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "durable_ruby_code_edit"
require "minitest/autorun"
