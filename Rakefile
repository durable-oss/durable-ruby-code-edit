# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"

Minitest::TestTask.create do |t|
  t.libs << "test"
  t.test_globs = FileList["test/**/*_test.rb"]
  t.framework = %(require "test_helper")
  t.warning = false
end

# The Gemfile leaves RuboCop out when PRISM_VERSION pins Prism.
if ENV.fetch("PRISM_VERSION", "").empty?
  require "rubocop/rake_task"
  RuboCop::RakeTask.new
end

desc "Check Gemfile.lock against the Ruby Advisory Database (fetches the latest advisories)"
task :audit do
  sh "bundle-audit", "check", "--update"
end

desc "Run the tests with coverage; fail below COVERAGE_MIN percent of lines (default 95) " \
     "or COVERAGE_BRANCH_MIN percent of branches (default 90)"
task :coverage do
  ENV["COVERAGE"] = "1"
  ENV["COVERAGE_MIN"] ||= "95"
  ENV["COVERAGE_BRANCH_MIN"] ||= "90"
  Rake::Task[:test].invoke
end

namespace :doc do
  desc "Generate the API documentation into doc/"
  task :api do
    sh "yard doc --fail-on-warning"
  end

  desc "Fail if YARD warns or any public method lacks documentation"
  task :check do
    sh "yard doc --no-save --no-output --fail-on-warning"
    stats = `yard stats --list-undoc`
    abort "undocumented methods:\n#{stats}" unless stats.match?(/^Methods:.*\(\s+0 undocumented\)/)
  end
end

desc "Everything CI runs: lint, dependency audit, tests with coverage, documentation check"
task check: %i[rubocop audit coverage doc:check]

task default: :check
