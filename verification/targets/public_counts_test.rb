# frozen_string_literal: true

# No place of the application leaves a run: a document made of folders full
# of an invented app's names holds none of them, and every count stays.
require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "numbers"
require_relative "slots"
require_relative "keep_runs"
require_relative "run_folder"

class PublicCountsTest < Minitest::Test
  def test_only_the_marker_for_a_scarp_override_is_public
    scarp = { "version" => "0.4.11", "flags" => [], "executable_override" => true }
    assert_equal({ "scarp" => scarp }, PublicCounts.of("scarp" => scarp))
    scarp["executable_override"] = "/private/zebra/scarp"
    refute PublicCounts.of("scarp" => scarp).fetch("scarp").key?("executable_override")
  end

  # Each name of the invented app starts with this word.
  APP = /zebra/i
  SCRIPT = File.join(__dir__, "numbers.rb")

  def record(dir)
    place = { "path" => "app/models/zebra.rb", "line" => 2, "column" => 4, "severity" => "error", "id" => "Ruby::NoMethod", "message" => "Zebra has no stripe" }
    FileUtils.mkdir_p(["#{dir}/own/slots", "#{dir}/own/gamma", "#{dir}/names/tests"])
    File.write("#{dir}/own/check-before.jsonl", "#{JSON.generate(place)}\n")
    File.write("#{dir}/own/summary.json", JSON.generate("untyped_roots" => { "nodes" => { "send" => 17, "(none)" => 1 }, "sends" => { "::Zebra#herd" => 17 } },
                                                        "defs_in_checked_files" => 9, "methods_typed" => 4, "ivars" => 3, "ivars_typed" => 1,
                                                        "untyped_calls" => [40, 31], "check_lines" => [1, 5]))
    slots = Slots.report({ "methods" => [{ "owner" => "::Zebra", "name" => "herd", "reason" => "Zebra gives nothing" },
                                         { "owner" => "::Zebra", "name" => "size", "type" => "::Integer" }] })
    File.write("#{dir}/own/slots/slots.json", JSON.generate(slots))
    summary = { "asked" => 1, "renamable" => 1, "renamable_with_other_assumptions" => 0, "refused" => 0, "groups" => { "no_type" => 0 }, "fixed_names" => 0,
                "free_renamable" => 1, "template_lines" => 0, "refused_by_reason" => { "Rails renders this template by default for zebra" => 1 },
                "unchecked_folders" => { "app/zebras" => 2 }, "interfaces" => { "::Zebra::_View" => 1 }, "sources" => { "::Zebra#herd" => 1 } }
    summary["scarp_flags"] = ["--exact-joins", "--past-nil", "--pattern-writes", "--untyped-answers=zebra:bool", "app/zebras"]
    %w[names names/tests].each do |folder|
      File.write("#{dir}/#{folder}/summary.json", JSON.generate(summary))
      File.write("#{dir}/#{folder}/verdicts.jsonl", JSON.generate(["Zebra#herd", true, []]))
    end
    File.write("#{dir}/names/tests/status", "0\n")
    File.write("#{dir}/names/refusal_sets.json", JSON.generate("freed_if_one_kind_went_away" => { "no type" => 2 }))
    File.write("#{dir}/names/calls.json", JSON.generate("files" => [{ "path" => "app/models/zebra.rb", "status" => "typed" }]))
    File.write("#{dir}/full.json", JSON.generate("diagnostics" => [place.merge("finding_id" => "app/models/zebra.rb:2")]))
    File.write("#{dir}/ledger.jsonl", "")
    File.write("#{dir}/stages.tsv", "job: rename\t3.5\n")
    RunFolder.write("#{dir}/run", last: [RunFolder.error("app/models/zebra.rb", 2, "Zebra has no stripe")], untyped: 12)
  end

  def run_numbers(*args)
    out, err, status = Open3.capture3("ruby", SCRIPT, *args)
    assert status.success?, err
    out
  end

  # Two jobs count their own files and a third joins the counts, so all
  # three outputs are public.
  def test_neither_half_nor_the_joined_document_names_the_app
    Dir.mktmpdir do |dir|
      output = record(dir)
      File.write("#{dir}/pipeline.json", run_numbers("pipeline-half", "parcels", output, "0", "--started", "2026-12-15T13:00:00Z"))
      File.write("#{dir}/gem.json", run_numbers("gem-half", "parcels", "--gem", "#{dir}/own", "0", "--renamable", "#{dir}/names", "0", "--full-check", "#{dir}/full.json", "0",
                                                "--full-check-tests", "#{dir}/full.json", "0", "--ledger", "#{dir}/ledger.jsonl", "--stages", "#{dir}/stages.tsv"))
      joined = run_numbers("join", "#{dir}/pipeline.json", "#{dir}/gem.json", "--require-numbers")
      KeepRuns.keep("#{dir}/kept", "2026-12-15T0300Z-abcdef0", [JSON.parse(joined)])
      texts = [*%w[pipeline gem].map { File.read("#{dir}/#{_1}.json") }, joined, *Dir["#{dir}/kept/**/*"].select { File.file?(_1) }.map { File.read(_1) }]
      assert_equal 7, texts.size
      texts.each { refute_match APP, _1 }

      document = JSON.parse(joined)
      history = JSON.parse(File.read("#{dir}/kept/kpi.jsonl"))
      %w[renamable renamable_tests].each do |group|
        assert_equal %w[--exact-joins --past-nil --pattern-writes], document.dig(group, "scarp_flags")
        assert_equal document.dig(group, "scarp_flags"), history.dig("targets", "parcels", group, "scarp_flags")
      end
      assert_equal({ "Ruby::NoMethod" => 1 }, document["errors_by_id"])
      assert_equal({ "nodes" => { "send" => 17, "(none)" => 1 } }, document.dig("gem", "untyped_roots"))
      assert_equal [["job: rename", 3.5]], document["stages"]
      assert_equal [{ "cause" => "other", "untyped" => 1, "freed_alone" => 1 }], document.dig("kpi", "slots", "causes")
      assert_equal [1, 1, Kpi::NO_CHECKOUT], [*document.dig("kpi", "check").values_at("lines", "places"), document.dig("kpi", "check", "reasons", "real")]
      assert_equal({ "no type" => 2 }, document.dig("kpi", "refusals", "freed_if_one_kind_went_away"))
      assert_equal 1, document.dig("kpi", "read", "ruby_files_read")
      refute document.key?("counted")
    end
  end

  def test_comparison_keeps_only_known_rename_flags
    flags = %w[--exact-joins --unknown --split-arguments --untyped-answers=x:bool]
    assert_equal %w[--exact-joins --split-arguments], PublicCounts.summary("scarp_flags" => flags).fetch("scarp_flags")
    refute PublicCounts.summary("asked" => 1).key?("scarp_flags")
  end

  # The halves and one job with every file give the same document.
  def test_the_joined_halves_are_the_document_of_one_job
    Dir.mktmpdir do |dir|
      run = { target: "parcels", output: record(dir), status: 0, sigfactory: "a" * 40, started: "2026-12-15T13:00:00Z" }
      gem = { gem: { folder: "#{dir}/own", status: 0 }, renamable: { folder: "#{dir}/names", status: 0 }, full_check: { file: "#{dir}/full.json", status: 0 } }
      clock = { trust: {}, finished: Time.utc(2026, 12, 15, 14) }
      apart = [Numbers.pipeline_half(**run), Numbers.gem_half(target: "parcels", **gem)].map { JSON.parse(JSON.generate(PublicCounts.of(_1))) }
      assert_equal JSON.parse(JSON.generate(PublicCounts.of(Numbers.of(**run, **gem, **clock)))), JSON.parse(JSON.generate(PublicCounts.of(Numbers.join(*apart, **clock))))
    end
  end

  # Every sentence that says why a number is missing passes.
  def test_every_reason_of_the_kpis_passes
    sentences = Kpi.constants.map { Kpi.const_get(_1) }.grep(String).select { _1.include?(" ") } + [Slots::NO_GAMMA, Slots::UNSPLIT]
    sentences.each { assert PublicCounts::SENTENCE.(_1), _1 }
  end

  def test_a_log_gives_the_premises_that_stopped_and_the_exit_alone
    log = ["premise stopped: cookies_conformance: actionpack lib/action_dispatch/jar.rb ActionDispatch::Jar#read@0: Zebra::Jar is prepended, at /home/zebra.rb:3\n",
           "observed: Zebra#herd\n", "\tfrom /home/verification/targets/numbers.rb:12:in 'Zebra#herd'\n", "verification/targets/zebra/app/zebra.rb:3: a warning\n", "app/models/zebra.rb:3: a warning\n", "premise stopped: Zebra\n", "exit 1: sigfactory abcdef0, parcels abcdef01 with patch abc123\n"]
    expected = ["premise stopped: cookies_conformance: actionpack lib/action_dispatch/jar.rb ActionDispatch::Jar#read@0", "verification/targets/numbers.rb:12", "exit 1: sigfactory abcdef0, parcels abcdef01 with patch abc123"]
    assert_equal expected, PublicCounts.log(log)
    assert_equal({ "status" => 1, "stopped" => expected }, PublicCounts.of("status" => 1, "log" => log))
  end

  # The other forms of a stop, and the notes that hid them.
  def test_a_log_gives_each_form_of_a_stop_and_no_note
    fold = "paper lib/paper/fold.rb Paper::Fold#crease@0"
    log = ["conformance cache: not kept: /home/verification/contracts/paper_conformance.rb:28 loads a file\n",
           "premise stopped: contracts/gems/paper/folds/folds.rb: #{fold}: nobody read the body c87a80662581, and folds_conformance did not run it\n",
           "premise stopped: folds_conformance: #{fold}: ran with a body that is not on the list\n",
           "premise stopped: #{fold} is not the active definition: Zebra is prepended\n",
           "premise stopped: folds_conformance: #{fold}: defined again at app/zebra.rb:3\n",
           "the step conformance folds failed\n", "the step Zebra::Jar failed\n"]
    assert_equal ["premise stopped: contracts/gems/paper/folds/folds.rb: #{fold}: nobody read the body c87a80662581",
                  "premise stopped: folds_conformance: #{fold}: ran with a body that is not on the list",
                  "premise stopped: #{fold}", "premise stopped: folds_conformance: #{fold}", "the step conformance folds failed"], PublicCounts.log(log)
  end

  # Whatever a later tool adds stays out until someone lists it.
  def test_a_part_that_no_one_listed_stays_out
    document = { "target" => "parcels", "status" => 0, "herds" => { "Zebra" => 1 }, "title" => "Zebra", "gem" => { "status" => 0, "rows" => [["Zebra", 1]] },
                 "comparison" => { "shipped-on" => { "asked" => 1, "parameters" => { "typed" => 1, "reasons" => { "Zebra" => 1 } },
                                                     "controller_variables" => [{ "variable" => "@zebra" }] } } }
    assert_equal({ "target" => "parcels", "status" => 0, "gem" => { "status" => 0 }, "comparison" => { "shipped-on" => { "asked" => 1, "parameters" => { "typed" => 1 } } } },
                 PublicCounts.of(document))
  end
end
