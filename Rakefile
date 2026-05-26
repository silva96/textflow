# frozen_string_literal: true

require "rake/testtask"

Rake::TestTask.new(:test) do |task|
  task.libs << "test"
  task.pattern = "test/**/*_test.rb"
end

task default: :test

desc "Compile Ruby files"
task :syntax do
  ruby_files = Dir["lib/**/*.rb"] + ["bin/textflow", "Rakefile"]
  ruby_files.each do |file|
    RubyVM::InstructionSequence.compile_file(file)
  end
  puts "syntax ok"
end
