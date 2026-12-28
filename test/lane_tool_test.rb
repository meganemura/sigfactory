# frozen_string_literal: true

require "test_helper"
require "fileutils"
require "tmpdir"
require "yaml"

load File.expand_path("../bin/lane", __dir__)

# bin/lane says which pull requests merge on green CI alone. A wrong "light"
# lets an unjudged type into main, so everything it does not know must need
# a verdict, and a verdict must count for its own commit alone.
class LaneToolTest < Minitest::Test
  SHA = "a" * 40
  REPORT = "Head: #{SHA}\nBase: #{"b" * 40}\n\n```ruby\nCASES = [].freeze\n```\n"
  CLEAR = "CLEAR\n\n#{REPORT}"

  def changed(path, deleted = 0) = Lane::Changed.new(path: path, deleted: deleted)

  def light?(*paths) = Lane.reasons(paths.map { changed(_1) }).empty?

  def with_answers(answers)
    asked = []
    original = Lane.method(:gh)
    Lane.define_singleton_method(:gh) do |*args|
      asked << args
      answers.fetch(answers.keys.find { |key| args.any? { _1.include?(key) } }) { raise "unexpected #{args.inspect}" }
    end
    yield asked
  ensure
    Lane.define_singleton_method(:gh, original)
  end

  def test_tools_docs_and_tests_are_light
    %w[bin/typing-list docs/goals.md docs/research/2026-12/28-x.md changelog/unreleased/x.md test/check_test.rb
       test/probes/topic/cases.rb verification/leaks/report.rb verification/metrics/dashboard.rb README.ja.md
       .agents/skills/sigfactory-integration/SKILL.md .github/workflows/metrics.yml sig/generated/sigfactory/cli.rbs].each do |path|
      assert light?(path), path
    end
  end

  def test_types_evidence_gates_and_the_unknown_are_judged
    %w[lib/sigfactory/cli.rb lib/sigfactory/ruby_places.json exe/sigfactory Gemfile Gemfile.lock sigfactory.gemspec
       test/fixture/shop/sig/sigfactory/order.rbs verification/contracts/README.md verification/lean/LedgerCheck.lean
       verification/metrics/premises.lock/rails.json .github/workflows/ci.yml .github/actions/shop-bundle/action.yml
       .agents/skills/sigfactory-verdict/SKILL.md .claude/skills bin/lane bin/probe bin/queue bin/review-pending bin/test test/ci_impact.rb test/test_helper.rb test/support/rails.rbs
       test/probes/.probeignore test/probes/topic/.probeignore Rakefile new/place.rb].each do |path|
      refute light?(path), path
    end
  end

  ROOT = File.expand_path("..", __dir__)

  # What the checks that a merge or a release waits for start, and every file
  # of the repository that this loads by a written path, without the tests.
  def drivers
    texts = %w[ci release reverted reviews verification].map { File.read("#{ROOT}/.github/workflows/#{_1}.yml") }
    found = texts.flat_map { |text| text.scan(%r{(?:\b(?:ruby|bash|exec)|load) "?((?:bin|verification)/[\w./-]+)}).flatten }
    found += File.read("#{ROOT}/verification/check.sh").scan(/\bruby ([\w\/]+\.rb)/).flatten.map { "verification/#{_1}" }
    all = []
    until found.empty?
      path = found.shift
      next if all.include?(path) || path.start_with?("lib/") || !File.file?("#{ROOT}/#{path}")

      all << path
      File.read("#{ROOT}/#{path}").scan(/(?:require_relative|expand_path\() ?"([^"#]+)"/).flatten.each do |loaded|
        ["", ".rb"].each { found << File.expand_path(loaded + _1, "#{ROOT}/#{File.dirname(path)}").delete_prefix("#{ROOT}/") }
      end
    end
    all.reject { _1.end_with?("_test.rb") }
  end

  def test_what_the_checks_run_is_judged
    found = drivers
    %w[verification/check.sh verification/metrics/premises.rb verification/returns/readers.rb bin/probe].each { assert_includes found, _1 }
    assert_empty found.select { light?(_1) }
    refute light?("verification/metrics/premises.ratchet.json")
    refute light?("test/fixture/shop/Gemfile.lock")
    refute light?("verification/business_shop/Gemfile.lock")
  end

  def test_one_judged_file_decides_for_the_whole_change
    assert_equal ["lib/sigfactory/cli.rb"], Lane.reasons([changed("docs/a.md"), changed("lib/sigfactory/cli.rb")]).map(&:first)
  end

  def test_a_probe_may_gain_lines_and_loses_none_unjudged
    assert_empty Lane.reasons([changed("test/probes/topic/cases.rb")])
    refute_empty Lane.reasons([changed("test/probes/topic/cases.rb", 1)])
  end

  def test_a_change_with_no_file_is_not_light
    refute_empty Lane.reasons([])
  end

  def test_a_file_renamed_out_of_lib_is_judged
    rows = [{ "filename" => "docs/old.md", "previous_filename" => "lib/sigfactory/old.rb", "deletions" => 0 }]
    with_answers("pulls/7/files" => rows) { assert_equal ["lib/sigfactory/old.rb"], Lane.reasons(Lane.of_pull("o/r", 7)).map(&:first) }
  end

  def test_the_local_change_of_a_rename_holds_both_paths
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        git = ->(*args) { system("git", "-c", "user.name=a", "-c", "user.email=a@example.com", *args, out: File::NULL, exception: true) }
        git.("init", "-q")
        FileUtils.mkdir_p(%w[lib docs])
        File.write("lib/a é.rb", "x\ny\n")
        git.("add", ".")
        git.("commit", "-qm", "one")
        git.("mv", "lib/a é.rb", "docs/a.rb")
        git.("commit", "-qm", "two")
        assert_equal [["docs/a.rb", 0], ["lib/a é.rb", 2]], Lane.local("HEAD^1..HEAD").map { [_1.path.dup.force_encoding("UTF-8"), _1.deleted] }.sort
      end
    end
  end

  def comment(id, body, role = "OWNER", at = "2026-12-28T10:00:00Z") = { "id" => id, "body" => body, "author_association" => role, "created_at" => at }

  def test_the_newest_verdict_of_an_account_with_a_role_counts
    with_answers("comments" => [comment(1, CLEAR), comment(2, "looks good", "OWNER", "2026-12-28T12:00:00Z")]) { assert_equal "CLEAR", Lane.verdict("o/r", SHA) }
    with_answers("comments" => [comment(2, "HOLD", "OWNER", "2026-12-28T11:00:00Z"), comment(1, CLEAR)]) { assert_equal "HOLD", Lane.verdict("o/r", SHA) }
    with_answers("comments" => [comment(1, CLEAR, "NONE"), comment(2, CLEAR.sub("CLEAR", "CLEARLY")), comment(3, "not CLEAR")]) { assert_nil Lane.verdict("o/r", SHA) }
  end

  def test_a_clear_with_nothing_to_run_again_changes_nothing
    bare = comment(2, "CLEAR\n\nlooks fine", "OWNER", "2026-12-28T12:00:00Z")
    with_answers("comments" => [bare]) { assert_nil Lane.verdict("o/r", SHA) }
    with_answers("comments" => [comment(1, "HOLD"), bare]) { assert_equal "HOLD", Lane.verdict("o/r", SHA) }
    with_answers("comments" => [comment(1, CLEAR), bare]) { assert_equal 1, Lane.newest("o/r", SHA)["id"] }
  end

  def test_a_fenced_block_is_read_as_markdown_reads_one
    ["```\n\nx\n```", "~~~ruby\nx\n~~~", "````\n```\nx\n```\n````", "  ```\n  x\n  ```"].each { assert Lane.fenced?(_1), _1 }
    ["", "x", "```\n```\nx\n```\n```", "```\n \n```", "`x`"].each { refute Lane.fenced?(_1), _1 }
  end

  def test_a_verdict_names_a_full_sha
    with_answers("comments" => { "html_url" => "u" }) do |asked|
      assert_raises(ArgumentError) { Lane.judge("o/r", "abc1234", "CLEAR", REPORT) }
      Lane.judge("o/r", SHA, "CLEAR", REPORT)
      assert_equal ["-X", "POST", "repos/o/r/commits/#{SHA}/comments", "-f", "body=CLEAR\n\n#{REPORT}"], asked.last
    end
  end

  # The maker and the agent that judges may share an account, so a verdict
  # with nothing to run again would be the maker's word.
  def test_a_report_names_both_revisions_and_holds_the_cases
    assert_nil Lane.lacks(REPORT, SHA)
    assert_nil Lane.lacks("CLEAR\n\n#{REPORT}", SHA)
    {
      "Head" => REPORT.sub(SHA, "c" * 40), "Base" => REPORT.sub("b" * 40, "main"), "Base: " => REPORT.sub("b" * 40, SHA),
      "cases" => REPORT.sub(/^CASES.*\n/, ""), "the cases" => REPORT.delete("`")
    }.each do |lack, report|
      assert_includes Lane.lacks(report, SHA), lack
      with_answers({}) { assert_raises(ArgumentError) { Lane.judge("o/r", SHA, "CLEAR", report) } }
    end
    with_answers({}) { assert_raises(ArgumentError) { Lane.judge("o/r", SHA, "CLEAR", REPORT + "x" * Lane::LONGEST) } }
  end

  def run_row(number, conclusion) = { "run_number" => number, "conclusion" => conclusion, "head_sha" => "s#{number}", "html_url" => "u#{number}" }

  def test_main_is_red_from_the_first_failure_after_the_last_success
    runs = [run_row(5, "cancelled"), run_row(4, "failure"), run_row(3, "failure"), run_row(2, "success"), run_row(1, "failure")]
    with_answers("ci.yml/runs" => { "workflow_runs" => runs.shuffle }) { assert_equal ["s2", run_row(3, "failure")], Lane.red_main("o/r") }
    with_answers("ci.yml/runs" => { "workflow_runs" => [run_row(5, "cancelled"), run_row(4, "success")] }) { assert_nil Lane.red_main("o/r") }
  end

  # The commit that Reviews has read is found by the name of one job.
  def test_reviews_has_the_job_that_review_pending_looks_for
    load File.expand_path("../bin/review-pending", __dir__) unless defined?(ReviewPending)
    jobs = YAML.load_file(File.expand_path("../.github/workflows/reviews.yml", __dir__)).fetch("jobs")
    assert_equal ReviewPending::READ, jobs.fetch("open").fetch("name")
  end
end
