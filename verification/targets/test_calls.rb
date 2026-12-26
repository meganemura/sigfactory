# frozen_string_literal: true

# Measure the test sources of a prepared copy with check_tests enabled.
# Run in the app bundle with this checkout on the load path. The report
# contains only totals. A missing file must not improve the percentage.
require "sigfactory"

module TestCalls
  PATTERN = %r{\A(?:spec|test)/.*\.rb\z}

  # Scarp follows a receiver chain up to the first typed expression.
  # Count the last untyped link once per affected call. Steep does not
  # export the chain, so keep its calls in the denominator as unknown.
  def self.roots(files)
    counts = Hash.new(0)
    files.each do |file|
      next unless file["status"] == "typed"

      file.fetch("calls", []).each do |call|
        next unless call["kind"] == "untyped"

        chain = call.fetch("receiver_chain", [])
        root = chain.take_while { _1["type"] == "untyped" }.last
        counts[root ? root.fetch("node") : "unknown"] += 1
      end
    end
    counts.sort_by { |name, count| [-count, name] }.to_h
  end

  def self.measure(project, paths)
    checked = project.checked_files.grep(PATTERN)
    expected = paths | checked
    files = project.call_files(checked)
    missing = expected - files.map { _1.fetch("path") }
    missing.each { |path| files << { "path" => path, "status" => "unread" } }
    coverage = Sigfactory::Stats.call_coverage(files).to_h
    coverage[:percentage] = nil if coverage[:incomplete]
    coverage.merge(untyped_roots: roots(files))
  end
end

if $PROGRAM_NAME == __FILE__
  project, facts, = Sigfactory::CLI.new(stdout: $stderr).send(:prepare, frozen: false)
  abort "Enable check_tests in a prepared copy first" unless facts&.check_tests
  paths = Dir.glob("{test,spec}/**/*.rb")
  abort "No test sources" if paths.empty?
  report = TestCalls.measure(project, paths).merge(
    check_tests: facts.check_tests, infer_types: facts.infer_types, check_templates: facts.check_templates
  )
  puts JSON.pretty_generate(report)
  exit 1 if report[:incomplete]
end
