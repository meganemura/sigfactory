# frozen_string_literal: true

# Measure a fresh base Writer run from an already prepared application.
# Read its facts and checked sources without booting it or writing signatures.
# --methods FILE also writes the per-method report (verified_methods.rb),
# and a failed run still writes it, as a measurement that is missing.
require_relative "../lean/selection"
require_relative "verified_methods"
require_relative "../../test/shop_facts"
require "optparse"

module VerifiedRbs
  # The CLI uses module calls to split model methods between the class
  # and _Record. Use the same layout for selection and attribution.
  def self.base_writer(root)
    workspace = Sigfactory::Workspace.new(root)
    facts = workspace.facts or raise "Prepare the application with sigfactory rbs first"
    project = Sigfactory::Project.open(root)
    project.reading(facts.libraries&.loaded || [])
    checked = project.checked_files
    declarations = Sigfactory::Declarations.read(root, project.libraries(Sigfactory::CLI::SIGNATURE))
    VerifiedGeneration::Observed.new(facts, declarations, workspace.outlines(facts, checked),
                                      workspace.contracts, written: workspace.written_variables(checked, facts),
                                      calls: workspace.module_calls(checked))
  end

  def self.phase(name)
    path = ENV["SIGFACTORY_VERIFICATION_PHASE_FILE"]
    File.write(path, name) if path
  end

  def self.revision(dir, path = nil) = git(dir, path ? "HEAD:#{path}" : "HEAD")

  # The folder of an app in its repository, "" at the repository's root.
  def self.prefix(dir) = git(dir, "--show-prefix")

  def self.git(dir, argument)
    out, status = Open3.capture2e("git", "-C", dir, "rev-parse", argument)
    status.success? ? out.chomp : nil
  end
end

if $PROGRAM_NAME == __FILE__
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  methods = nil
  deadline = nil
  app = nil
  OptionParser.new do |o|
    o.banner = "Usage: bundle exec ruby verification/metrics/verified_rbs.rb [--methods FILE] [APP]"
    o.on("--methods FILE") { methods = _1 }
    # Seconds to spend finding the contracts that unclaimed definitions stand on.
    o.on("--attribute SECONDS", Float) { deadline = [:from_now, _1] }
    # The same, ending that many seconds after the command started, so a
    # caller with a timeout gives the search whatever the comparison left.
    o.on("--attribute-until SECONDS", Float) { deadline = [:from_start, _1] }
    # The app's name in the report, where the folder's name is not it.
    o.on("--app NAME") { app = _1 }
  end.parse!
  abort "Usage: bundle exec ruby verification/metrics/verified_rbs.rb [--methods FILE] [APP]" if ARGV.size > 1
  checkout = File.expand_path("../..", __dir__)
  shop = ARGV.empty?
  root = shop ? ShopFacts.dir : File.expand_path(ARGV.first)
  identity = { app: app || (shop ? "shop" : File.basename(root)), revision: VerifiedRbs.revision(checkout),
               app_revision: shop ? nil : VerifiedRbs.revision(root), app_root: VerifiedRbs.prefix(root),
               fixture: shop ? VerifiedRbs.revision(checkout, "test/fixture/shop") : nil }
  begin
    VerifiedRbs.phase(:workspace)
    writer = VerifiedRbs.base_writer(root)
    VerifiedRbs.phase(:compare)
    report, seen = VerifiedGeneration.compare(writer, detail: true)
    if methods
      VerifiedRbs.phase(:attribution)
      origins = if deadline
                  unclaimed = seen.fetch(:all).keys - seen.fetch(:base).keys - writer.members.map(&:method_name)
                  from, seconds = deadline
                  until_at = (from == :from_start ? started : Process.clock_gettime(Process::CLOCK_MONOTONIC)) + seconds
                  VerifiedMethods.attribute(unclaimed, writer.given, writer.method(:files_without),
                                            ->(files) { VerifiedGeneration.definitions(files, nil) }, deadline: until_at)
                end
      VerifiedRbs.phase(:report)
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
