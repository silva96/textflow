# frozen_string_literal: true

require_relative "lib/textflow/version"

Gem::Specification.new do |spec|
  spec.name = "textflow"
  spec.version = TextFlow::VERSION
  spec.authors = ["Benjamin"]
  spec.summary = "Ubuntu tray text assistant for clipboard transforms."
  spec.description = "Translate, rewrite, and dictate text from a tray dropdown."
  spec.homepage = "https://github.com/silva96/textflow"
  spec.license = "MIT"
  spec.metadata = {
    "bug_tracker_uri" => "https://github.com/silva96/textflow/issues",
    "source_code_uri" => "https://github.com/silva96/textflow"
  }
  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir["bin/*", "lib/**/*.rb", "README.md", "LICENSE"]
  spec.bindir = "bin"
  spec.executables = ["textflow"]
  spec.require_paths = ["lib"]

  spec.add_dependency "ffi", "~> 1.17"
  spec.add_dependency "ruby_llm", "~> 1.15"

  spec.add_development_dependency "minitest", "~> 5.0"
  spec.add_development_dependency "rake", "~> 13.0"
end
