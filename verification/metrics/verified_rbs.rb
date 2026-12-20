# frozen_string_literal: true

# Measure a fresh base Writer run from an already prepared application.
# Read its facts and checked sources without booting it or writing signatures.
# --methods FILE also writes the per-method report (verified_methods.rb),
# and a failed run still writes it, as a measurement that is missing.
require_relative "../lean/selection"
require_relative "verified_methods"
require "optparse"

module VerifiedRbs
  def self.revision(dir, path = nil)
    out, status = Open3.capture2e("git", "-C", dir, "rev-parse", path ? "HEAD:#{path}" : "HEAD")
    status.success? ? out.strip : nil
  end
end

if $PROGRAM_NAME == __FILE__
  methods = nil
  budget = nil
  OptionParser.new do |o|
    o.banner = "Usage: bundle exec ruby verification/metrics/verified_rbs.rb [--methods FILE] [APP]"
    o.on("--methods FILE") { methods = _1 }
    # Seconds to spend finding the contracts that unclaimed definitions stand on.
    o.on("--attribute SECONDS", Float) { budget = _1 }
  end.parse!
  abort "Usage: bundle exec ruby verification/metrics/verified_rbs.rb [--methods FILE] [APP]" if ARGV.size > 1
  checkout = File.expand_path("../..", __dir__)
  shop = ARGV.empty?
  root = File.expand_path(ARGV.first || File.join(checkout, "test/fixture/shop"))
  identity = { app: File.basename(root), revision: VerifiedRbs.revision(checkout),
               app_revision: shop ? nil : VerifiedRbs.revision(root),
               fixture: shop ? VerifiedRbs.revision(checkout, "test/fixture/shop") : nil }
  begin
    workspace = Sigfactory::Workspace.new(root)
    facts = workspace.facts or raise "Prepare the application with sigfactory rbs first"
    project = Sigfactory::Project.open(root)
    project.reading(facts.libraries&.loaded || [])
    checked = project.checked_files
    declarations = Sigfactory::Declarations.read(root, project.libraries(Sigfactory::CLI::SIGNATURE))
    writer = VerifiedGeneration::Observed.new(facts, declarations, workspace.outlines(facts, checked),
                                               workspace.contracts, written: workspace.written_variables(checked, facts))
    report, seen = VerifiedGeneration.compare(writer, detail: true)
    if methods
      origins = if budget
                  unclaimed = seen.fetch(:all).keys - seen.fetch(:base).keys - writer.members.map(&:method_name)
                  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + budget
                  VerifiedMethods.attribute(unclaimed, writer.given, writer.method(:files_without),
                                            ->(files) { VerifiedGeneration.definitions(files, nil) }, deadline:)
                end
      document = VerifiedMethods.build(members: writer.members, contract_of: writer.method(:contract_of),
                                       seen:, report:, origins:, **identity)
      File.write(methods, JSON.pretty_generate(document) + "\n")
    end
  rescue StandardError => e
    File.write(methods, JSON.pretty_generate(VerifiedMethods.failed(e.message.lines.first&.strip || e.class.name, **identity)) + "\n") if methods
    abort e.message
  end
  puts JSON.pretty_generate(report)
end
