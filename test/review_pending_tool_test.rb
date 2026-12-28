# frozen_string_literal: true

require "test_helper"
require "fileutils"
require "tmpdir"

load File.expand_path("../bin/review-pending", __dir__)

# bin/review-pending stops a release while a merged change waits for its
# review, so it must find each open review issue, name the change it refers
# to once with its merge commit, and fail loudly when GitHub does not answer.
class ReviewPendingToolTest < Minitest::Test
  def with_answers(answers)
    asked = []
    original = ReviewPending.method(:gh)
    ReviewPending.define_singleton_method(:gh) do |*args|
      asked << args
      key = args.first
      answers.fetch(answers.keys.find { key.include?(_1) }) { raise "unexpected #{args.inspect}" }
    end
    yield asked
  ensure
    ReviewPending.define_singleton_method(:gh, original)
  end

  def issue(number, body, created = "2026-12-19T12:00:00Z") = { "number" => number, "title" => "i#{number}", "body" => body, "html_url" => "i#{number}", "created_at" => created }

  def test_both_reviews_of_one_change_make_one_row_and_a_commit_counts_too
    sha = "a" * 40
    answers = {
      "queue%3A%20soundness" => [issue(20, "Refs #5\n\ntext"), issue(22, "Refs #{sha}\n\ntext"), { "number" => 9, "pull_request" => {} }],
      "queue%3A%20runtime" => [issue(21, "Refs #5\n\ntext")],
      "pulls/5" => { "title" => "t5", "merged_at" => "2026-12-19T10:00:00Z", "merge_commit_sha" => "b5", "html_url" => "u5" }
    }
    with_answers(answers) do
      rows = ReviewPending.pending("o/r")
      assert_equal [5, 22], rows.map { _1["number"] }
      assert_equal [["queue: soundness", "queue: runtime"], [20, 21], "b5"], rows.first.values_at("labels", "issues", "merge_commit_sha")
      assert_equal sha, rows.last["merge_commit_sha"]
    end
  end

  def test_queues_count_open_reviews_and_name_the_oldest
    found = { "queue: soundness" => [issue(30, "Refs #1", "2026-12-19T12:00:00Z"), issue(31, "Refs #2", "2026-12-19T09:00:00Z")],
              "queue: runtime" => [] }
    queues = ReviewPending.queues(found)
    assert_equal({ "open" => 2, "oldest" => 31, "oldest_opened_at" => "2026-12-19T09:00:00Z" }, queues["queue: soundness"])
    assert_equal({ "open" => 0, "oldest" => nil, "oldest_opened_at" => nil }, queues["queue: runtime"])
  end

  # Runs the block in a repository of three commits, oldest first; the second
  # changes lib/ and the third is the release.
  def with_history
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        git = ->(*args) { system("git", "-c", "user.name=a", "-c", "user.email=a@example.com", *args, out: File::NULL, exception: true) }
        git.("init", "-q")
        shas = %w[docs/a.md lib/a.rb lib/version.rb].map do |path|
          FileUtils.mkdir_p(File.dirname(path))
          File.write(path, "x")
          git.("add", ".")
          git.("commit", "-qm", path)
          `git rev-parse HEAD`.strip
        end
        yield shas
      end
    end
  end

  def run_row(number, sha, conclusion, status: "completed") = { "id" => number, "run_number" => number, "head_sha" => sha, "status" => status, "conclusion" => conclusion }

  def jobs(conclusion, name: ReviewPending::READ) = { "jobs" => [{ "name" => name, "conclusion" => conclusion }] }

  def test_the_newest_run_whose_issues_are_open_says_how_far_main_was_read
    with_history do |first, second, third|
      # Run 4 waits, 3 was replaced while it waited, 2 found a wrong type and
      # opened its issues all the same, 1 is older.
      answers = { "reviews.yml/runs" => { "workflow_runs" => [run_row(4, third, nil, status: "pending"), run_row(3, third, "cancelled"), run_row(2, second, "failure"), run_row(1, first, "success")] },
                  "runs/3/jobs" => { "jobs" => [] }, "runs/2/jobs" => jobs("success"), "runs/1/jobs" => jobs("success") }
      with_answers(answers) { assert_equal second, ReviewPending.read_through("o/r") }
      with_answers(answers.merge("runs/2/jobs" => jobs("skipped"))) { assert_equal first, ReviewPending.read_through("o/r") }
    end
  end

  def test_a_run_from_before_the_job_and_a_commit_of_another_history_say_nothing
    with_history do |first, second, _|
      runs = [run_row(2, "f" * 40, "success"), run_row(1, second, "success")]
      with_answers("reviews.yml/runs" => { "workflow_runs" => runs }, "runs/2/jobs" => jobs("success"), "runs/1/jobs" => jobs("success", name: "open")) do
        assert_nil ReviewPending.read_through("o/r")
      end
      assert first
    end
  end

  def test_a_release_waits_for_a_merge_that_no_run_has_read
    with_history do |first, second, third|
      read = ->(sha) { with_answers("reviews.yml/runs" => { "workflow_runs" => [run_row(1, sha, "success")] }, "runs/1/jobs" => jobs("success")) { ReviewPending.unread("o/r") } }
      assert_match(/up to #{first[0, 9]} only/, read.(first))
      assert_nil read.(second)
      assert_nil read.(third)
      with_answers("reviews.yml/runs" => { "workflow_runs" => [] }) { assert_match(/no run/, ReviewPending.unread("o/r")) }
    end
  end

  def test_a_failed_request_raises
    error = assert_raises(RuntimeError) { ReviewPending.gh("repos/meganemura/sigfactory/no-such-endpoint-for-test") }
    assert_match(/gh api/, error.message)
  rescue Errno::ENOENT
    skip "gh is not installed"
  end

  def test_age_reads_minutes_then_hours
    now = Time.parse("2026-12-19T12:00:00Z")
    assert_equal "45m", ReviewPending.age("2026-12-19T11:15:00Z", now)
    assert_equal "3h05m", ReviewPending.age("2026-12-19T08:55:00Z", now)
  end
end
