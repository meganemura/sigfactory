# frozen_string_literal: true

require "json"
require_relative "changed_tests"

# The fast pull request pass. Main runs the whole test suite and Reviews
# compares both sides of every probe. A schedule and a release run both.
# Selecting files leaves the commands, sharding and verdicts to bin/test
# and bin/probe. A change to their inputs outside this list runs in full.
module CIImpact
  ORDINARY = %r{\A(?:lib/.+\.rb|sig/generated/.+\.rbs|test/(?:.+_test\.rb|probes/[^/]+/[^/]+\.rb)|changelog/unreleased/[^/]+\.md|docs/.+|[^/]+\.md)\z}
  # The development stubs check lib itself, not the projects it writes.
  # Keep routing verified, types and scarp independently. Never
  # count a README or a verification script as a library's matching test.
  SUPPORT = %r{\A(?:
    sig-deps/[^/]+\.rbs |
    \.agents/skills/[^/]+/SKILL\.md |
    test/probes/[^/]+/README\.md |
    verification/(?:README\.md|(?:leaks|inference|promises|targets)/[^/]+\.(?:rb|lean|md))
  )\z}x
  CORE = %r{\Alib/sigfactory(?:\.rb|/(?:contracts|definitions|bodies|closed_world|signatures|reading|writer|reflect)(?:/|\.rb))}
  # Never defer the group and owner regressions, even on unrelated edits.
  CRITICAL = %w[expect-owners group-dispatch spec-groups rspec-let class-method-overrides unlisted-overrides guarded-reads].freeze
  CHECKS = %w[ci_impact rbs_progress definitions contract_types contracts contracts_key closed_world_contracts].freeze

  def self.changed
    out, err, status = Open3.capture3("git", "diff", "--no-renames", "--name-only", "-z", "HEAD^1", "HEAD")
    raise "cannot read pull request paths: #{err}" unless status.success?

    out.split("\0")
  end

  # Exercise the selector itself on a workflow-only change. Do not
  # combine this exception with changes to the program or its inputs.
  TOOLING = %w[.github/workflows/ci.yml test/ci_impact.rb test/ci_impact_test.rb
               .agents/skills/sigfactory-ci-speed/SKILL.md AGENTS.md].freeze

  def self.full?(paths)
    return false if !paths.empty? && (paths - TOOLING).empty?
    return true if paths.empty?

    paths.each do |path|
      return true if !path.ascii_only? || CORE.match?(path) || path.start_with?("test/fixture/")
      return true unless ORDINARY.match?(path) || SUPPORT.match?(path)
    end

    paths.any? { _1.start_with?("lib/") } &&
      paths.none? { _1.start_with?("test/") && _1.end_with?(".rb") && File.file?(_1) }
  end

  def self.tests(paths, files, times)
    direct = ChangedTests.among(paths, files)
    slow = times.filter_map { |name, seconds| name.split("#").first if seconds >= 5 }.uniq
    files.select do |file|
      next true if direct.include?(file) || CHECKS.include?(File.basename(file, "_test.rb"))

      text = File.read(file)
      # Keep lightweight units. Whole changed files and the tests named
      # after the changed library above include slow integration examples.
      !text.include?("Shop.") && text.scan(/^\s*class (\w+Test)\b/).flatten.intersection(slow).empty?
    end
  end

  # A single generator file with both its regression suite and a changed
  # Shop case can use a focused probe pass. Keep bin/test whole, including
  # slow integration tests. Reviews compares every remaining Shop on main.
  COVERAGE = {
    "lib/sigfactory/signatures.rb" => "test/booted_contracts_test.rb",
    "lib/sigfactory/closed_world.rb" => "test/closed_world_test.rb"
  }.freeze
  DISPATCH = %w[factory-dispatch receiver-lists holds-by-receiver library-overrides method-objects].freeze

  def self.focused?(paths, files)
    library, *others = paths.grep(%r{\Alib/})
    suite = COVERAGE[library]
    return false unless suite && others.empty? && paths.include?(suite)
    return false unless paths.all? { _1.ascii_only? && ORDINARY.match?(_1) && File.file?(_1) }

    (paths & files).any? { File.read(_1).match?(/^SHOP\s*=/) }
  end

  def self.pr_probes(paths, files)
    return [] if File.exist?("test/probes/.probeignore")
    return probes(paths, files) unless full?(paths)
    return [] unless focused?(paths, files)

    probes(paths, files, extra: DISPATCH)
  end

  def self.probes(paths, files, extra: [])
    topics = CRITICAL + paths.filter_map { _1[%r{\Atest/probes/([^/]+)/}, 1] }
    topics += extra
    seen = {}
    files.select do |file|
      topic = File.basename(File.dirname(file))
      # All plain examples, all examples in affected and critical topics,
      # and a stable Shop example from every other topic.
      next true if topics.include?(topic) || !File.read(file).match?(/^SHOP\s*=/)

      first = !seen.key?(topic)
      seen[topic] = true
      first
    end
  end
end

if $PROGRAM_NAME == __FILE__
  command = ARGV.fetch(0)
  paths = CIImpact.changed
  case command
  when "bin/test"
    files = Dir["test/**/*_test.rb"].reject { _1.include?("/fixture/") }.sort
    selected = CIImpact.full?(paths) ? [] : CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
  when "bin/probe"
    abort "expected test/probes" unless ARGV.pop == "test/probes"
    files = Dir["test/probes/**/*cases*.rb"].sort
    selected = CIImpact.pr_probes(paths, files)
  else
    abort "unknown command"
  end
  warn "#{command}: #{selected.empty? ? 'full' : selected.size} of #{files.size} files"
  selected = ["test/probes"] if selected.empty? && command == "bin/probe"
  exec Gem.ruby, *ARGV, *selected
end
