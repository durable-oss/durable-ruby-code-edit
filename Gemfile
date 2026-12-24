# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# CI pins Prism to check the oldest and newest versions the gemspec allows.
prism_version = ENV.fetch("PRISM_VERSION", "")
gem "prism", prism_version unless prism_version.empty?
# RuboCop needs a newer Prism than the oldest ones CI pins, so leave it out of those bundles.
gem "rubocop", "~> 1.87", require: false if prism_version.empty?

gem "bundler-audit", "~> 0.9", require: false
gem "minitest", "~> 5"
gem "rake", "~> 13"
gem "simplecov", "~> 0.22", require: false
gem "yard", "~> 0.9", require: false
