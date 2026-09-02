# frozen_string_literal: true

require "rake"

desc "Run the test suite"
task :test do
  Dir["test/**/*_test.rb"].sort.each do |test_file|
    ruby "-Ilib:test", test_file
  end
end

desc "Build the gem with strict validation"
task :build do
  sh "gem build rshelly.gemspec --strict"
end

task default: :test
