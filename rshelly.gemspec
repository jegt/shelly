Gem::Specification.new do |spec|
  spec.name = "rshelly"
  spec.version = File.read(File.expand_path("lib/rshelly/version.rb", __dir__)).match(/VERSION = "([^"]+)"/)[1]
  spec.authors = ["Jonas Egton"]

  spec.summary = "Ruby library and CLI for managing Shelly Gen1 and Gen2 devices"
  spec.description = "The rshelly Ruby library and shelly command for discovery, inspection, control, metering, and firmware management of Shelly Gen1 and Gen2+ devices."
  spec.homepage = "https://github.com/jegt/rshelly"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.metadata["allowed_push_host"] = "https://rubygems.org"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*.rb"] + Dir["exe/*"] + ["README.md", "LICENSE.txt"]
  spec.bindir = "exe"
  spec.executables = ["shelly"]
  spec.require_paths = ["lib"]
end
