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

  # Only the unit suite can narrow here. The probe command itself must
  # still run on every case. Keep its callers and the review queue that
  # consumes its changes, even when those tests are slow.
  PROBE_TESTS = %w[test/probe_tool_test.rb test/probe_mutate_test.rb test/probe_variants_tool_test.rb
                   test/queue_tool_test.rb].freeze

  # A draft can change what the checker sees both in an application
  # and in its tests. Always keep both Shop suites alongside the unit
  # tests when the command reaches the test matrix.
  HAND_TESTS = %w[test/check_hand_test.rb test/check_hand_shop_test.rb test/draft_helpers_shop_test.rb].freeze

  # Both queue and review-pending load lane. The argument binding and
  # ledger tests run Lean models directly, outside the proof jobs.
  MAINTENANCE = %w[bin/lane bin/queue bin/review-pending bin/changelog].freeze
  CALLERS = %w[test/lane_tool_test.rb test/queue_tool_test.rb test/review_pending_tool_test.rb
               test/changelog_test.rb test/argument_binding_test.rb test/ledger_test.rb].freeze
  COMPANIONS = %r{\A(?:
    Archspec\.rb | test/probes/[^/]+/README\.md |
    verification/(?:README\.md|(?:architecture|semantics|lean)/[^/]+) |
    lean_to_ruby/[^/]+ | docs/.+\.md | \.agents/skills/(?:.+\.md|sigfactory-verdict/scripts/shop_check\.rb)
  )\z}x

  # Changes confined to the review workflow and CI wiring keep
  # every tool that reads probe results, including the review queue.
  REVIEWS = ".github/workflows/reviews.yml"

  def self.full_tests?(paths)
    if paths.include?(REVIEWS) && (paths - TOOLING - [REVIEWS]).empty?
      return !(PROBE_TESTS + CALLERS + [REVIEWS]).all? { File.file?(_1) }
    end
    if paths.intersect?(MAINTENANCE) && !paths.include?("bin/probe")
      others = paths - MAINTENANCE - CALLERS - TOOLING
      return true unless others.all? { COMPANIONS.match?(_1) }

      return !(MAINTENANCE + CALLERS).all? { File.file?(_1) }
    end
    if paths.include?("bin/check-hand")
      # This draft is copied by check_hand_test, not loaded as a probe case.
      draft = "test/probes/lazy-collections/draft.rb"
      return true if paths.include?(draft) && !File.file?(draft)

      others = paths - HAND_TESTS - ["bin/check-hand", draft]
      return true unless others.all? { _1.match?(%r{\A(?:changelog/unreleased/[^/]+|docs/.+)\.md\z}) }
      return false if (HAND_TESTS + ["bin/check-hand"]).all? { File.file?(_1) }
    end
    probe_files = %w[bin/probe .github/workflows/reviews.yml AGENTS.md bin/queue]
    if paths.include?("bin/probe") && (paths - PROBE_TESTS - probe_files).empty?
      return true if paths.include?("bin/queue") && !(MAINTENANCE + CALLERS).all? { File.file?(_1) }
      return false if (PROBE_TESTS + ["bin/probe"]).all? { File.file?(_1) }
    end
    full?(paths)
  end

  def self.tests(paths, files, times)
    direct = ChangedTests.among(paths, files)
    # Before the collection cases moved out, the collection job also ran
    # the ordinary CLI, init and Shop assertions on every library change.
    direct |= %w[test/cli_test.rb test/init_test.rb test/shop_test.rb] if paths.any? { _1.start_with?("lib/") }

    direct |= CALLERS if paths.intersect?(MAINTENANCE) || paths.include?(REVIEWS)
    direct |= HAND_TESTS if paths.include?("bin/check-hand")
    direct |= PROBE_TESTS if paths.include?("bin/probe") || paths.include?(REVIEWS)
    slow = times.filter_map { |name, seconds| name.split("#").first if seconds >= 5 }.uniq
    files.select do |file|
      next true if direct.include?(file) || CHECKS.include?(File.basename(file, "_test.rb"))

      text = File.read(file)
      # Keep lightweight units. Whole changed files and the tests named
      # after the changed library above include slow integration examples.
      !text.include?("Shop.") && text.scan(/^\s*class (\w+Test)\b/).flatten.intersection(slow).empty?
    end
  end

  def self.probes(paths, files)
    topics = CRITICAL + paths.filter_map { _1[%r{\Atest/probes/([^/]+)/}, 1] }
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
    selected = CIImpact.full_tests?(paths) ? [] : CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
  when "bin/probe"
    abort "expected test/probes" unless ARGV.pop == "test/probes"
    files = Dir["test/probes/**/*cases*.rb"].sort
    selected = (CIImpact.full?(paths) || File.exist?("test/probes/.probeignore")) ? [] : CIImpact.probes(paths, files)
  else
    abort "unknown command"
  end
  warn "#{command}: #{selected.empty? ? 'full' : selected.size} of #{files.size} files"
  selected = ["test/probes"] if selected.empty? && command == "bin/probe"
  exec Gem.ruby, *ARGV, *selected
end
