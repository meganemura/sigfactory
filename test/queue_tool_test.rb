# frozen_string_literal: true

require "test_helper"
require "time"
require "uri"
require "tmpdir"
require "fileutils"

load File.expand_path("../bin/queue", __dir__)

# bin/queue lets agents share a list of work on GitHub, so two
# agents must never both hold one item, a claim must run out when its agent
# stops, and only the holder may finish the item.
class QueueToolTest < Minitest::Test
  T0 = Time.parse("2026-12-19T12:00:00Z")

  def marker(event, by, at, till = nil, pr: nil)
    data = { "event" => event, "by" => WorkQueue.tag(by), "at" => at.utc.iso8601 }
    data["until"] = till.utc.iso8601 if till
    data["pr"] = pr if pr
    { "id" => rand(1_000_000), "body" => "<!-- bin/queue #{JSON.generate(data)} -->\ntext" }
  end

  def test_the_earlier_of_two_claims_holds_the_item
    comments = [marker("claim", "a", T0, T0 + 3600), marker("claim", "b", T0 + 1, T0 + 3601)]
    assert_equal WorkQueue.tag("a"), WorkQueue.holder(comments, T0 + 60).by
  end

  def test_a_claim_runs_out_and_another_agent_may_take_it
    comments = [marker("claim", "a", T0, T0 + 3600)]
    assert_nil WorkQueue.holder(comments, T0 + 3601)
    comments << marker("claim", "b", T0 + 4000, T0 + 7600)
    assert_equal WorkQueue.tag("b"), WorkQueue.holder(comments, T0 + 4001).by
  end

  def test_done_by_the_holder_frees_the_item_and_done_by_another_does_not
    comments = [marker("claim", "a", T0, T0 + 3600), marker("done", "b", T0 + 10)]
    assert_equal WorkQueue.tag("a"), WorkQueue.holder(comments, T0 + 20).by
    comments << marker("done", "a", T0 + 30)
    assert_nil WorkQueue.holder(comments, T0 + 40)
  end

  def test_the_holder_extends_its_own_claim
    comments = [marker("claim", "a", T0, T0 + 600), marker("claim", "a", T0 + 300, T0 + 3900)]
    assert_equal T0 + 3900, WorkQueue.holder(comments, T0 + 1000).until
  end

  def test_comments_without_a_marker_count_for_nothing
    comments = [{ "id" => 1, "body" => "LGTM" }, { "id" => 2, "body" => "<!-- bin/queue {bad -->" }]
    assert_nil WorkQueue.holder(comments, T0)
  end

  def test_a_queue_is_named_and_reads_issues
    assert_equal({ issues: ["queue: soundness"] }, WorkQueue.queue("soundness"))
    assert_equal({ issues: ["queue: soundness", "queue: runtime"] }, WorkQueue.queue("review"))
    assert_equal({ issues: ["queue: contract"] }, WorkQueue.queue("contract"))
    assert_raises(ArgumentError) { WorkQueue.queue("queue: x") }
  end

  # A fake GitHub that keeps the comments and labels of one item.
  def with_github(comments: [], labels: [])
    asked = []
    original = WorkQueue.method(:gh)
    WorkQueue.define_singleton_method(:gh) do |*args|
      asked << args
      path = args.find { _1.start_with?("repos/") }
      method = args[args.index("-X") + 1] if args.include?("-X")
      body = args.find { _1.start_with?("body=") }&.delete_prefix("body=")
      case [method, path]
      in [nil, %r{/comments\?}] then comments.dup
      in ["POST", %r{/comments\z}]
        posted = { "id" => comments.size + 100, "body" => body }
        comments << posted
        posted
      in ["DELETE", %r{issues/comments/(\d+)}] then comments.reject! { _1["id"] == Regexp.last_match(1).to_i } && nil
      in ["POST", %r{/labels\z}] then labels << args.find { _1.start_with?("labels[]=") }.delete_prefix("labels[]=")
      in ["DELETE", %r{/labels/(.+)\z}] then labels.delete(URI.decode_www_form_component(Regexp.last_match(1))) && []
      in ["PATCH", _] then labels << :closed
      end
    end
    yield comments, labels, asked
  ensure
    WorkQueue.define_singleton_method(:gh, original)
  end

  def test_claim_posts_a_marker_and_the_label
    with_github do |comments, labels|
      held = WorkQueue.claim("o/r", 7, by: "r6", minutes: 30, now: T0)
      assert_equal WorkQueue.tag("r6"), held.by
      assert_equal T0 + 1800, held.until
      assert_match(/^Taken until 2026-12-19T12:30Z\.\z/, comments.last["body"])
      assert_equal ["claimed"], labels
    end
  end

  def test_claim_refuses_an_item_someone_else_holds
    with_github(comments: [marker("claim", "r7", T0, T0 + 3600)]) do |comments|
      error = assert_raises(WorkQueue::Taken) { WorkQueue.claim("o/r", 7, by: "r6", now: T0 + 60) }
      assert_match(/held by another agent until 2026-12-19T13:00Z/, error.message)
      assert_equal 1, comments.size
    end
  end

  def test_a_claim_on_a_held_item_posts_nothing
    with_github do |comments, labels|
      comments << marker("claim", "r7", T0, T0 + 3600)
      error = assert_raises(WorkQueue::Taken) { WorkQueue.claim("o/r", 7, by: "r6", now: T0 - 1) }
      assert_match(/held by another agent/, error.message)
      assert_equal [WorkQueue.tag("r7")], WorkQueue.events(comments).map { _1["by"] }
      assert_empty labels
    end
  end

  def test_a_claim_that_loses_the_race_after_posting_is_withdrawn
    rival = marker("claim", "r7", T0, T0 + 3600)
    with_github do |comments, labels|
      original = WorkQueue.method(:comment)
      WorkQueue.define_singleton_method(:comment) do |*args, **kw|
        comments << rival # the rival posted first, between our read and our post
        original.call(*args, **kw)
      end
      error = assert_raises(WorkQueue::Taken) { WorkQueue.claim("o/r", 7, by: "r6", now: T0 + 1) }
      assert_match(/taken by another agent at the same moment/, error.message)
      assert_equal [WorkQueue.tag("r7")], WorkQueue.events(comments).map { _1["by"] }
      assert_empty labels
    ensure
      WorkQueue.define_singleton_method(:comment, original)
    end
  end

  def test_done_removes_the_labels_and_only_the_holder_may_finish
    with_github(comments: [marker("claim", "r6", T0, T0 + 3600)], labels: ["claimed", "review: soundness"]) do |comments, labels|
      assert_raises(WorkQueue::Taken) { WorkQueue.finish("o/r", 7, by: "r7", event: "done", now: T0 + 60) }
      WorkQueue.finish("o/r", 7, by: "r6", event: "done", remove: ["review: soundness"], note: "No new hole.", now: T0 + 60)
      assert_empty labels
      assert_match(/^Done\. Removed `review: soundness`\.\n\nNo new hole\./, comments.last["body"])
      assert_nil WorkQueue.holder(comments, T0 + 61)
    end
  end

  def test_a_done_with_a_pull_request_holds_the_item_until_the_issue_closes
    with_github(comments: [marker("claim", "r6", T0, T0 + 3600)], labels: ["claimed"]) do |comments, labels|
      WorkQueue.finish("o/r", 7, by: "r6", event: "done", close: true, pr: 12, now: T0 + 60)
      assert_match(/^Done in #12; this issue closes when it merges\./, comments.last["body"])
      refute_includes labels, :closed
      held = WorkQueue.holder(comments, T0 + (400 * 86_400))
      assert_equal [WorkQueue.tag("r6"), 12], [held.by, held.pr]
      assert_raises(WorkQueue::Taken) { WorkQueue.claim("o/r", 7, by: "r7", now: T0 + 120) }
      WorkQueue.finish("o/r", 7, by: "r6", event: "release", note: "PR closed unmerged", now: T0 + 180)
      assert_nil WorkQueue.holder(comments, T0 + 181)
    end
  end

  def test_a_hold_lasts_a_day_and_names_no_agent
    with_github do |comments|
      held = WorkQueue.claim("o/r", 7, by: "R&D1", now: T0)
      assert_equal T0 + 86_400, held.until
      refute_includes comments.last["body"], "R&D1"
    end
  end

  def test_the_stated_risk_comes_from_a_label_or_the_description
    assert_equal "high", WorkQueue.declared_risk({ "labels" => [{ "name" => "risk: high" }], "body" => "Risk: low" })
    assert_equal "high", WorkQueue.declared_risk({ "body" => "Types x. Risk: high. The probes did not change." })
    assert_equal "medium", WorkQueue.declared_risk({ "body" => "## Risk\n\nMedium: the switch is off by default." })
    assert_equal "medium", WorkQueue.declared_risk({ "body" => "- **Risk:** `medium` (soundness)" })
    assert_nil WorkQueue.declared_risk({ "body" => "No word on it." })
  end

  def test_the_higher_risk_wins
    assert_equal "high", WorkQueue.higher("medium", "high")
    assert_equal "medium", WorkQueue.higher(nil, "medium")
    assert_nil WorkQueue.higher(nil, nil)
  end

  def test_the_footer_goes_under_the_comment
    with_github do |comments|
      WorkQueue.claim("o/r", 7, by: "r6", now: T0, footer: "---\nfoot")
      assert comments.last["body"].end_with?("\n\n---\nfoot")
    end
  end
  def test_fill_adds_the_library_rows_of_every_table_largest_first
    one = { "causes" => [{ "cause" => "library method with no type: cache", "untyped" => 20, "freed_alone" => 19 },
                         { "cause" => "render outside an action", "untyped" => 99, "freed_alone" => 99 }] }
    two = { "kpi" => { "slots" => { "causes" => [{ "cause" => "library method with no type: cache", "untyped" => 2, "freed_alone" => 2 },
                                                 { "cause" => "library method with no type: params", "untyped" => 30, "freed_alone" => 30 }] } } }
    assert_equal [["params", { "untyped" => 30, "freed_alone" => 30, "tables" => 1 }], ["cache", { "untyped" => 22, "freed_alone" => 21, "tables" => 2 }]],
                 WorkQueue.contract_wants([one, two])
  end

  def test_nearby_contracts_are_the_folders_that_name_the_method
    Dir.mktmpdir do |dir|
      root = File.join(dir, "verification/contracts")
      FileUtils.mkdir_p("#{root}/gems/g/one")
      FileUtils.mkdir_p("#{root}/gems/g/two")
      File.write("#{root}/README.md", "Owner#cache")
      File.write("#{root}/gems/g/one/contract.rb", %("Store#cache: 3"))
      File.write("#{root}/gems/g/two/contract.rb", %("Store#cached: 3"))
      assert_equal ["verification/contracts/gems/g/one"], WorkQueue.nearby_contracts("cache", root: root)
    end
  end

  def test_the_contract_issue_names_the_method_and_its_slots
    title, body = WorkQueue.contract_issue("cache", { "untyped" => 22, "freed_alone" => 21, "tables" => 2 }, [])
    assert_equal "Contract wanted: cache", title
    assert_includes body, "22 slots in the measured apps (2 cause tables), 21 of them held by this cause alone."
    assert_includes body, "No contract names `#cache` yet."
  end

  def test_add_opens_an_issue_once_per_title
    issues = [{ "number" => 4, "title" => "Contract wanted: cache", "state" => "closed" }]
    original = WorkQueue.method(:gh)
    WorkQueue.define_singleton_method(:gh) do |*args|
      if args.include?("POST")
        issue = { "number" => 9, "title" => args.find { _1.start_with?("title=") }.delete_prefix("title="), "labels" => args.grep(/\Alabels/) }
        issues << issue
        issue
      else
        issues.dup
      end
    end
    queue = WorkQueue.queue("contract")
    found, fresh = WorkQueue.add("o/r", queue, title: "Contract wanted: cache", body: "b")
    assert_equal [4, false], [found["number"], fresh]
    made, fresh = WorkQueue.add("o/r", queue, title: "Contract wanted: params", body: "b")
    assert_equal [9, true, ["labels[]=queue: contract"]], [made["number"], fresh, made["labels"]]
    assert_raises(ArgumentError) { WorkQueue.add("o/r", WorkQueue.queue("review"), title: "t", body: "b") }
  ensure
    WorkQueue.define_singleton_method(:gh, original)
  end
  def test_a_contributor_without_write_access_still_claims_and_finishes
    with_github(comments: [], labels: []) do |comments|
      original = WorkQueue.method(:gh)
      WorkQueue.define_singleton_method(:gh) do |*args|
        raise "gh api: Resource not accessible by integration (HTTP 403)" if args.any? { _1.include?("/labels") } || args.include?("PATCH")

        original.call(*args)
      end
      _, err = capture_io do
        assert_equal WorkQueue.tag("fork"), WorkQueue.claim("o/r", 7, by: "fork", now: T0).by
        WorkQueue.finish("o/r", 7, by: "fork", event: "done", remove: ["review: soundness"], close: true, now: T0 + 60)
      end
      assert_match(/not allowed to label #7 claimed; the comment stands/, err)
      assert_match(/not allowed to close #7/, err)
      assert_nil WorkQueue.holder(comments, T0 + 61)
    ensure
      WorkQueue.define_singleton_method(:gh, original)
    end
  end
  def test_a_token_that_cannot_comment_or_open_an_issue_stops_the_command
    original = WorkQueue.method(:gh)
    WorkQueue.define_singleton_method(:gh) do |*args|
      raise "gh api: Resource not accessible by integration (HTTP 403)" if args.include?("POST")

      []
    end
    error = assert_raises(WorkQueue::NotAllowed) { WorkQueue.claim("o/r", 7, by: "r6", now: T0) }
    assert_match(/may not comment on #7.*stop and tell your user/, error.message)
    error = assert_raises(WorkQueue::NotAllowed) { WorkQueue.add("o/r", WorkQueue.queue("contract"), title: "t", body: "b") }
    assert_match(/may not open an issue/, error.message)
  ensure
    WorkQueue.define_singleton_method(:gh, original)
  end

  def test_the_command_exits_4_when_the_token_cannot_write
    Dir.mktmpdir do |dir|
      gh = File.join(dir, "gh")
      File.write(gh, "#!/bin/sh\ncase \"$*\" in *POST*) echo 'gh: Resource not accessible by integration (HTTP 403)' >&2; exit 1;; *) echo '[]';; esac\n")
      File.chmod(0o755, gh)
      _, err, status = Open3.capture3({ "PATH" => "#{dir}:#{ENV.fetch("PATH")}" }, RbConfig.ruby, "bin/queue", "contract", "claim", "7", "--as", "r6")
      assert_equal 4, status.exitstatus, err
      assert_match(/stop and tell your user/, err)
    end
  end

  def probe_row(base, now, base_type: nil, now_type: nil)
    { "file" => "test/probes/k/cases.rb", "label" => "c", "target" => "Q#get", "checker" => "scarp",
      "base" => { "verdict" => base, "type" => base_type }, "now" => { "verdict" => now, "type" => now_type } }
  end

  def test_a_type_that_appears_or_changes_is_high_risk
    kind, gained, = WorkQueue.risk(probe_changes: [probe_row("untyped", "ok", now_type: "::Integer")], signature_diff: "")
    assert_equal ["high", 1], [kind, gained.size]
    kind, = WorkQueue.risk(probe_changes: [probe_row("ok", "HOLE", base_type: "::Integer", now_type: "::String")], signature_diff: "")
    assert_equal "high", kind
  end

  def test_an_unknown_binding_still_has_a_written_type
    gained = probe_row("untyped", "unknown", now_type: "Value")
    lost = probe_row("unknown", "untyped", base_type: "Value")
    same = probe_row("unknown", "ok", base_type: "Value", now_type: "Value")
    assert_equal "high", WorkQueue.risk(probe_changes: [gained], signature_diff: "").first
    assert_equal "medium", WorkQueue.risk(probe_changes: [lost], signature_diff: "").first
    assert_nil WorkQueue.risk(probe_changes: [same], signature_diff: "").first
  end

  def test_a_type_that_only_goes_away_is_medium_risk
    kind, gained, lost = WorkQueue.risk(probe_changes: [probe_row("ok", "untyped", base_type: "::Integer")], signature_diff: "")
    assert_equal ["medium", 0, 1], [kind, gained.size, lost.size]
  end

  def test_no_change_of_type_asks_for_no_review
    kind, = WorkQueue.risk(probe_changes: [probe_row("error", "untyped")], signature_diff: "")
    assert_nil kind
  end

  def test_the_fixture_signatures_count_too
    diff = <<~DIFF
      --- a/test/fixture/shop/sig/sigfactory/order.rbs
      +++ b/test/fixture/shop/sig/sigfactory/order.rbs
      -  def total: () -> untyped
      +  def total: () -> ::Integer
    DIFF
    assert_equal "high", WorkQueue.risk(probe_changes: [], signature_diff: diff).first
    assert_equal "medium", WorkQueue.risk(probe_changes: [], signature_diff: diff.tr("-+", "+-").sub("+++", "---").sub("---", "+++")).first
  end

  def test_a_missing_probe_file_reads_as_a_gained_type
    assert_equal "high", WorkQueue.risk(probe_changes: [{ "file" => "x.json", "label" => "no probe changes file", "now" => { "verdict" => "ok" } }], signature_diff: "").first
  end
  def test_a_high_risk_change_opens_a_soundness_and_a_runtime_issue_that_refer_to_it
    made = []
    original = WorkQueue.method(:add)
    WorkQueue.define_singleton_method(:add) { |_repo, queue, title:, body:| made << [queue, title, body]; [{ "number" => made.size }, true] }
    WorkQueue.open_reviews("o/r", { "number" => 5, "title" => "Type x" }, "high", gained: ["case: untyped -> ::Integer"])
    assert_equal [["queue: soundness"], ["queue: runtime"]], made.map(&:first).map { _1[:issues] }
    assert_equal "Soundness review of #5: Type x", made.first[1]
    assert made.all? { _1[2].start_with?("Refs #5\n") }
    assert_includes made.first[2], "- `case: untyped -> ::Integer`"
  ensure
    WorkQueue.define_singleton_method(:add, original)
  end

  def without_issues
    made = []
    original = WorkQueue.method(:add)
    WorkQueue.define_singleton_method(:add) { |_repo, queue, title:, body:| made << queue[:issues].first; [{ "number" => made.size }, true] }
    yield
    made
  ensure
    WorkQueue.define_singleton_method(:add, original)
  end

  def test_a_change_judged_before_its_merge_gets_no_soundness_review_after_it
    change = { "number" => 5, "title" => "Type x" }
    assert_equal ["queue: runtime"], without_issues { WorkQueue.open_reviews("o/r", change, "high", judged: true) }
    assert_empty without_issues { WorkQueue.open_reviews("o/r", change, "medium", judged: true) }
  end

  # Runs the block in a repository with one commit for each hash of files.
  def with_history(*steps)
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        git = ->(*args) { system("git", "-c", "user.name=a", "-c", "user.email=a@example.com", *args, out: File::NULL, exception: true) }
        git.("init", "-q")
        shas = steps.map do |files|
          files.each { |path, text| FileUtils.mkdir_p(File.dirname(path)); File.write(path, text) }
          git.("add", ".")
          git.("commit", "-qm", "step", "--allow-empty")
          `git rev-parse HEAD`.strip
        end
        yield shas
      end
    end
  end

  SHOP_SIGNATURE = "test/fixture/shop/sig/sigfactory/order.rbs"

  def range_risks(shas, rows, traces = {}) = WorkQueue.range_risks(shas.drop(1).map { { "commit" => _1 } }, shas.first, shas.last, rows, traces)

  def test_the_probes_of_a_range_count_for_each_merge_that_can_move_a_type
    with_history({ "lib/a.rb" => "1" }, { "lib/a.rb" => "2" }, { "docs/a.md" => "1" }, { "lib/a.rb" => "3" }) do |shas|
      found = range_risks(shas, [probe_row("untyped", "ok", now_type: "::Integer")])
      assert_equal ["high", nil, "high"], found.map { _1["kind"] }
    end
  end

  # The rows of a trace, each by its key, with the two answers given.
  def traced(row, base, now) = { WorkQueue.row_key(row) => row.merge("base" => base, "now" => now) }

  def test_a_traced_row_counts_for_the_merges_that_moved_it
    row = probe_row("untyped", "ok", now_type: "::Integer")
    was, is = row.values_at("base", "now")
    other = { "verdict" => "ok", "type" => "::String" }
    broken = { "verdict" => "error", "type" => nil }
    moves, before, after = traced(row, was, is), traced(row, was, was), traced(row, is, is)
    with_history({ "lib/a.rb" => "1" }, { "lib/a.rb" => "2" }, { "lib/a.rb" => "3" }, { "lib/a.rb" => "4" }) do |shas|
      kinds = ->(*traces) { range_risks(shas, [row], shas.drop(1).zip(traces).to_h.compact).map { _1["kind"] } }
      assert_equal [nil, "high", nil], kinds.(before, moves, after)
      assert_equal [nil, "high", "high"], kinds.(before, moves, nil), "a merge with no trace"
      assert_equal [nil, "high", "high"], kinds.(before, moves, {}), "a trace without the row"
      assert_equal %w[high high high], kinds.(before, before, after), "a row that no merge moved"
      # The merge in the middle did it, while the first one's fault hid it.
      [broken, other].each do |cover|
        assert_equal %w[high high high], kinds.(traced(row, was, cover), traced(row, cover, cover), traced(row, cover, is))
      end
      # Both ends broken alike say nothing of what lies between them.
      stopped = probe_row("untyped", "error")
      found = range_risks(shas, [stopped], shas.drop(1).zip([traced(stopped, was, broken), traced(stopped, broken, broken), traced(stopped, was, was)]).to_h)
      assert_equal [true, true, false], found.map { _1["broken"] }
      # A shard that left no file is no row of a case, so no trace clears it.
      missing = WorkQueue.moved_rows(["/nowhere/changes-3.json"])
      assert_equal [true] * 3, range_risks(shas, missing, shas.drop(1).to_h { [_1, moves] }).map { _1["broken"] }
    end
  end

  # The case runs on code that never knew the head's bin/probe.
  def test_a_merge_from_before_a_change_of_the_harness_is_not_traced
    with_history({ "lib/a.rb" => "1" }, { "lib/a.rb" => "2" }, { "bin/probe" => "2", "lib/a.rb" => "3" }, { "lib/a.rb" => "4" },
                 { "lib/a.rb" => "5", SHOP_SIGNATURE => "class Order\nend\n" }) do |shas|
      assert_equal [false, false, true, true], shas.drop(1).map { WorkQueue.same_harness?(_1, shas.last) }
    end
  end

  def test_a_trace_that_was_cut_off_is_no_answer
    Dir.mktmpdir do |dir|
      row = probe_row("untyped", "ok", now_type: "::Integer")
      File.write(File.join(dir, "aaa.json"), JSON.generate("changed" => [row], "asked" => [row]))
      File.write(File.join(dir, "bbb.json"), '{"rows": 16, "chan')
      File.write(File.join(dir, "ccc.json"), JSON.generate("changed" => []))
      traces = nil
      assert_match(/bbb\.json does not read\n.*ccc\.json does not read|ccc\.json does not read\n.*bbb\.json does not read/, capture_io { traces = WorkQueue.traces(dir) }.last)
      assert_equal({ "aaa" => { WorkQueue.row_key(row) => row } }, traces)
    end
  end

  def test_the_trace_runs_the_files_of_the_moved_rows_on_each_merge
    ran = []
    original = WorkQueue.method(:trace_one)
    WorkQueue.define_singleton_method(:trace_one) do |commit, files, checkers, into|
      ran << [commit, files, checkers]
      # The one of the last merge stops before it writes.
      File.write(File.join(into, "#{commit}.json"), JSON.generate("asked" => [{ "file" => "a_cases.rb", "label" => "x", "target" => "A#x", "checker" => "scarp" }])) if ran.size == 1
    end
    with_history({ "lib/a.rb" => "1" }, { "lib/a.rb" => "2" }, { "docs/a.md" => "1" }, { "lib/a.rb" => "3" }) do |shas|
      row = { "file" => "a_cases.rb", "label" => "x", "target" => "A#x", "checker" => "scarp" }
      capture_io { WorkQueue.trace(WorkQueue.commits(shas.first, shas.last), [row, row, { "file" => "gone", "missing" => true }], shas.last, "traces") }
      assert_equal [shas[1], shas[3]].map { [_1, ["a_cases.rb"], ["scarp"]] }, ran
      assert_equal({ shas[1] => { WorkQueue.row_key(row) => row } }, WorkQueue.traces("traces"))
    end
  ensure
    WorkQueue.define_singleton_method(:trace_one, original)
  end

  # A row that changed with no merge that could change it is a gap in what
  # bin/lane knows, so no merge is left out for it.
  def test_a_change_that_no_merge_explains_counts_for_all
    with_history({ "docs/a.md" => "0" }, { "docs/a.md" => "1" }, { "bin/x" => "1" }) do |shas|
      assert_equal %w[high high], range_risks(shas, [probe_row("untyped", "ok", now_type: "::Integer")]).map { _1["kind"] }
    end
  end

  def test_a_signature_counts_for_its_own_merge_and_not_once_it_is_taken_back
    typed = "  def total: () -> ::Integer\n"
    untyped = "  def total: () -> untyped\n"
    with_history({ SHOP_SIGNATURE => untyped }, { SHOP_SIGNATURE => typed }, { "lib/a.rb" => "2" }) do |shas|
      assert_equal ["high", nil], range_risks(shas, []).map { _1["kind"] }
    end
    with_history({ SHOP_SIGNATURE => untyped }, { SHOP_SIGNATURE => typed }, { SHOP_SIGNATURE => untyped }) do |shas|
      assert_equal [nil, nil], range_risks(shas, []).map { _1["kind"] }
    end
  end

  # The type stands as it was and a value stopped fitting it, or its run
  # stopped: no type moved, so the kind alone would ask for nothing.
  def test_a_row_that_breaks_under_a_type_that_stays_asks_for_a_soundness_review
    hole = { "base" => { "verdict" => "ok", "type" => "::Integer" }, "now" => { "verdict" => "HOLE", "type" => "::Integer" } }
    assert_nil WorkQueue.risk(probe_changes: [hole], signature_diff: "").first
    with_history({ "lib/a.rb" => "1" }, { "lib/a.rb" => "2" }, { "docs/a.md" => "1" }) do |shas|
      [hole, probe_row("untyped", "error")].each do |row|
        assert_equal ["medium", nil], range_risks(shas, [row]).map { WorkQueue.asked(_1, nil) }
        assert_equal ["high", "medium"], range_risks(shas, [row]).zip(["high", "medium"]).map { |merge, stated| WorkQueue.asked(merge, stated) }
      end
    end
  end

  # Runs the block in a repository with one commit for each message.
  def with_messages(*messages)
    with_history({ "a" => "0" }) do
      messages.each { system("git", "-c", "user.name=a", "-c", "user.email=a@example.com", "commit", "-q", "--allow-empty", "-m", _1, exception: true) }
      yield
    end
  end

  # A GitHub that knows these pull requests, and the merge commit of one.
  def with_pulls(*pulls)
    original = WorkQueue.method(:gh)
    WorkQueue.define_singleton_method(:gh) do |path|
      number = path[%r{/pulls/(\d+)\z}, 1]
      next pulls.find { _1["number"] == number.to_i } if number

      sha = path[%r{/commits/(\h+)/pulls\z}, 1]
      pulls.select { _1["merge_commit_sha"].to_s.start_with?(sha) }
    end
    made = []
    add = WorkQueue.method(:add)
    WorkQueue.define_singleton_method(:add) { |_repo, queue, title:, body:| made << [queue[:issues], title, body]; [{ "number" => 1 }, true] }
    yield
    made
  ensure
    WorkQueue.define_singleton_method(:gh, original)
    WorkQueue.define_singleton_method(:add, add) if add
  end

  def test_a_revert_is_read_from_the_title_and_a_revert_of_a_revert_is_none
    with_messages(%(Merge pull request #5 from o/b\n\nRevert "Type x"), %(Revert "Type y" (#6)), %(Revert the lock of scarp),
                  %(Revert "Revert "Type y""), %(Reapply "Type x"), "Reverted issues get a queue", "Type z\n\nRevert this when it is slow.") do
      assert_equal [%(Revert "Type x"), %(Revert "Type y"), "Revert the lock of scarp"], WorkQueue.reverts("HEAD").map { _1["title"] }
    end
  end

  def test_a_reverted_change_gets_an_issue_that_names_what_it_closed
    with_messages("Merge pull request #4 from o/a\n\nType x", %(Merge pull request #5 from o/b\n\nRevert "Type x")) do
      revert = WorkQueue.reverts("HEAD").first
      made = with_pulls({ "number" => 4, "title" => "Type x", "body" => "Closes #2 and fixes #3." },
                        { "number" => 5, "title" => %(Revert "Type x"), "body" => "Reverts #4 to return main to green.", "merged_at" => "t", "merge_commit_sha" => revert["commit"] }) { WorkQueue.open_reverted("o/r", revert) }
      labels, title, body = made.fetch(0)
      assert_equal [["queue: reverted"], "Bring back #4, reverted by #5: Type x"], [labels, title]
      assert body.start_with?("Refs #5\n")
      assert_includes body, "Issues that closed with it and may be open work again: #2, #3."
    end
  end

  def test_what_a_revert_took_back_is_found_in_each_form_people_write
    with_messages("Merge pull request #4 from o/a\n\nType x", "Type y (#7)", "Type z (#8)", "Type w (#9)", "Last") do
      numbers = ->(title, text) { WorkQueue.reverted_numbers("o/r", { "title" => title, "commit" => "HEAD" }, text) }
      merge = `git rev-parse HEAD~1`.strip
      with_pulls({ "number" => 9, "merged_at" => "t", "merge_commit_sha" => merge }) do
        assert_equal [4], numbers.(%(Revert "Type x"), "")
        assert_equal [7], numbers.(%(Revert "Type y"), "")
        assert_equal [8], numbers.("Revert it", "Reverts o/r#8")
        assert_equal [8], numbers.("Revert it", %(Revert "Merge pull request #8 from o/c"))
        assert_equal [9], numbers.("Revert it", "This reverts commit #{merge}.")
        assert_equal [9], numbers.("Revert it", "This reverts commit #{merge[0, 10]}.")
        assert_empty numbers.("Revert it", "Main was red, see #3.")
      end
    end
  end

  def test_a_revert_that_may_mean_several_changes_names_none
    with_messages("Same (#7)", "Type z (#8)", "Merge pull request #9 from o/a\n\nSame", "Once (#10)", "Last") do
      numbers = ->(title, text) { WorkQueue.reverted_numbers("o/r", { "title" => title, "commit" => "HEAD" }, text) }
      merge = `git rev-parse HEAD~1`.strip
      two = [8, 10].map { { "number" => _1, "merged_at" => "t", "merge_commit_sha" => merge } }
      with_pulls(*two) do
        assert_empty numbers.(%(Revert "Same"), "")
        assert_equal [7], numbers.(%(Revert "Same"), "Reverts #7")
        assert_equal [10], numbers.(%(Revert "Once"), "")
        assert_empty numbers.("Revert it", "Reverts other/repo#8")
        assert_equal [8], numbers.("Revert it", "Reverts O/R#8")
        assert_equal [10], numbers.(%(Revert "Once"), "Reverts other/repo#8")
        assert_empty numbers.("Revert it", "This reverts commit #{merge}.")
        assert_empty numbers.("Revert it", "This reverts commit #{"ab" * 20}.")
        assert_empty numbers.("Revert it", "Reverts #3, which is an issue.")
      end
    end
  end
  def test_a_revert_that_names_nothing_still_gets_its_issue
    with_messages("Revert the lock of scarp") do
      revert = WorkQueue.reverts("HEAD").first
      _, title, body = with_pulls { WorkQueue.open_reverted("o/r", revert) }.fetch(0)
      assert_equal "Bring back what #{revert["commit"][0, 12]} reverted: Revert the lock of scarp", title
      assert_includes body, "does not name the pull request it took back"
    end
  end

  def test_a_new_wrong_type_or_a_missing_shard_is_not_covered_by_a_verdict
    assert WorkQueue.broken?(probe_row("ok", "HOLE"))
    assert WorkQueue.broken?(probe_row("untyped", "error"))
    refute WorkQueue.broken?(probe_row("HOLE", "HOLE", now_type: "::Integer"))
    refute WorkQueue.broken?(probe_row("untyped", "ok"))
    assert WorkQueue.broken?({ "file" => "x.json", "missing" => true, "now" => { "verdict" => "ok" } })
  end
end
