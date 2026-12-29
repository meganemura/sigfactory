# frozen_string_literal: true

# Run only inside the approved disposable bundle. Preserve the actual
# call rows as a private file for paired static edits.
require_relative "../../targets/test_calls"

abort "Expected offline test copy" unless ENV["SIGFACTORY_ALLOW_BOOT"] == "1" && ENV["RAILS_ENV"] == "test"
project, facts, = Sigfactory::CLI.new(stdout: $stderr).send(:prepare, frozen: false)
abort "Enable tests" unless facts&.check_tests && facts.infer_types && facts.check_templates
paths = Dir.glob("{test,spec}/**/*.rb")
abort "Empty source set" if paths.empty?

class Capture
  attr_reader :project, :rows

  def initialize(project)
    @project = project
  end

  def checked_files = project.checked_files

  def call_files(paths)
    @rows = project.call_files(paths)
  end
end

capture = Capture.new(project)
coverage = TestCalls.measure(capture, paths)
File.open(ARGV.fetch(0), File::WRONLY | File::CREAT | File::EXCL, 0600) do |io|
  io.puts JSON.generate(files: capture.rows)
end
unchecked = project.unchecked_sources(capture.rows.map { _1.fetch("path") })
puts JSON.generate(coverage.merge(partial_files: unchecked.size, percentage: unchecked.empty? ? coverage[:percentage] : nil))
