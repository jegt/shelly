# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "rshelly"
  spec.version = File.read(File.expand_path("lib/rshelly/version.rb", __dir__)).match(/VERSION = "([^"]+)"/)[1]
  spec.authors = ["Jonas Tehler"]
  spec.email = ["jonas@tehler.se"]

  spec.summary = "Ruby library and CLI for managing Shelly Gen1 and Gen2 devices"
  spec.description = "The rshelly Ruby library and shelly command for discovery, inspection, control, metering, and firmware management of Shelly Gen1 and Gen2+ devices."
  spec.homepage = "https://github.com/jegt/rshelly"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "#{spec.homepage}/tree/main"
  spec.metadata["documentation_uri"] = "#{spec.homepage}/blob/main/README.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["allowed_push_host"] = "https://rubygems.org"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*.rb"] + Dir["exe/*"] + ["README.md", "CHANGELOG.md", "LICENSE.txt"]
  spec.bindir = "exe"
  spec.executables = ["shelly"]
  spec.require_paths = ["lib"]
end
