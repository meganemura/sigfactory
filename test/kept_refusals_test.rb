# frozen_string_literal: true

require "test_helper"
require_relative "probes/compact-overload/diagnostics"

# What Steep said of a refused call is kept under .sigfactory/cache/, and
# stands only while nothing it was said about has changed. Each test plants
# an answer Steep would not give: a check that prints it took the kept one.
class KeptRefusalsTest < Minitest::Test
  STEEPFILE = "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n"
  # An invented gem of an RBS collection, as `rbs collection install` leaves it.
  SOURCE = <<~YAML
    source:
      type: git
      name: ruby/gem_rbs_collection
      revision: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
      remote: https://example.invalid/collection.git
      repo_dir: gems
  YAML
  RUBY = "class Probe\n  def use(box, given)\n    box.at(given).upcase\n  end\nend\n"
  BOX = "class Box\n  def at: (Integer) -> Integer\n        | (String) -> String\nend\n"
  LIBRARY = ".gem_rbs_collection/lantern_ledger/1.0/lantern_ledger.rbs"
  REFUSALS = Sigfactory::Workspace::REFUSALS

  def setup
    skip "only scarp's project asks Steep" unless Sigfactory::ScarpProject.available?
  end

  def app
    Dir.mktmpdir do |dir|
      { "Steepfile" => STEEPFILE, "app/probe.rb" => RUBY, "app/other.rb" => "class Other\nend\n", "sig/box.rbs" => BOX,
        "sig/probe.rbs" => "class Probe\n  def use: (Box box, untyped given) -> untyped\nend\nclass Other\nend\n",
        LIBRARY => "class LanternLedger\nend\n", ".gem_rbs_collection/lantern_ledger/1.0/.rbs_meta.yaml" => "name: lantern_ledger\nversion: '1.0'\n#{SOURCE}",
        "rbs_collection.yaml" => "sources: []\npath: .gem_rbs_collection\n",
        "rbs_collection.lock.yaml" => "---\npath: \".gem_rbs_collection\"\ngems:\n- name: lantern_ledger\n  version: '1.0'\n#{SOURCE.gsub(/^/, "  ")}" }.each { |path, text| Probe.write(dir, path, text) }
      yield dir
    end
  end

  def check(dir, paths = [])
    project = Sigfactory::Project.open(dir, refusals: File.join(dir, REFUSALS))
    yield project if block_given?
    project.diagnostics(paths).map { |row, _| "#{row.path}:#{row.line} #{row.id}" }
  end

  def kept(dir) = JSON.parse(File.read(File.join(dir, REFUSALS), encoding: "UTF-8"))

  # Says of the call that no other overload explains its refusal.
  def plant(dir)
    entries = kept(dir)
    assert_equal [[3, 18, "Ruby::NoMethod"]], entries.fetch("app/probe.rb").fetch("refusals")
    entries["app/probe.rb"]["refusals"] = []
    File.write(File.join(dir, REFUSALS), JSON.generate(entries))
  end

  # The project that asks Steep keeps the signatures between two checks and
  # hands on only what changed.
  def test_one_project_says_what_a_new_one_says_after_each_change_of_the_signatures
    app do |dir|
      project = Sigfactory::Project.new(dir)
      texts = { "app/probe.rb" => RUBY }
      box = File.join(dir, "sig/box.rbs")
      steps = [
        -> {},
        -> { File.write(box, BOX.sub("(String) -> String", "(String) -> Integer")) },
        -> { File.write(box, BOX) },
        -> { File.write(File.join(dir, "sig/more.rbs"), "class Integer\n  def upcase: () -> String\nend\n") },
        -> { File.delete(File.join(dir, "sig/more.rbs")) }
      ]
      said = steps.map do |step|
        step.call
        given = project.read_as(project).refused_by_choice(texts)
        assert_equal Sigfactory::Project.new(dir).refused_by_choice(texts), given
        given.fetch("app/probe.rb").size
      end
      assert_equal [1, 0, 1, 0, 1], said
    end
  end

  def test_a_block_pass_on_an_empty_list_is_left_to_the_wrapped_list_check
    %w[Array(given) Array(given).compact].each do |list|
      app do |dir|
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "#{list}.map(&:to_i)"))
        assert_equal ["app/probe.rb:3 Ruby::BlockTypeMismatch"], check(dir), list
        refute File.exist?(File.join(dir, REFUSALS)), list
      end
    end
  end

  def test_a_symbol_block_on_a_fixed_list_needs_no_second_checker
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.gsub(/-> (Integer|String)/, "-> Array[Integer]"))
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "box.at(given).map(&:upcase)"))
      assert_equal ["app/probe.rb:3 Ruby::BlockTypeMismatch"], check(dir)
      refute File.exist?(File.join(dir, REFUSALS))
    end
  end

  def test_a_block_pass_on_a_typed_list_can_need_another_overload
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.gsub(/-> (Integer|String)/) { "-> Array[#{Regexp.last_match(1)}]" })
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "box.at(given).map(&:upcase)"))
      assert_empty check(dir)
      assert kept(dir).fetch("app/probe.rb").fetch("refusals").any?
    end
  end

  def test_a_call_on_the_element_of_an_empty_list_stays_for_the_wrapped_list_check
    ["Array(given).map { |one| one.to_i }", "Array(given).compact.map { _1.to_i }"].each do |expression|
      app do |dir|
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", expression))
        assert_equal ["app/probe.rb:3 Ruby::NoMethod"], check(dir), expression
        refute File.exist?(File.join(dir, REFUSALS)), expression
      end
    end
  end

  def test_a_block_on_a_fixed_receiver_needs_no_second_checker
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.gsub(/-> (Integer|String)/, "-> Array[Integer]"))
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "box.at(given).map { |one| one.upcase }"))
      assert_equal ["app/probe.rb:3 Ruby::NoMethod"], check(dir)
      refute File.exist?(File.join(dir, REFUSALS))
    end
  end

  def test_a_block_call_with_an_argument_still_checks_the_choice
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.gsub(/-> (Integer|String)/, "-> Array[Integer]"))
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "box.at(given).each_slice(1) { |slice| slice.upcase }"))
      assert_equal ["app/probe.rb:3 Ruby::NoMethod"], check(dir)
      assert kept(dir).key?("app/probe.rb")
    end
  end

  def test_a_typed_block_parameter_can_still_have_another_reading
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.gsub(/-> (Integer|String)/) { "-> Array[#{Regexp.last_match(1)}]" })
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "box.at(given).map { |one| one.upcase }"))
      assert_empty check(dir)
      assert kept(dir).fetch("app/probe.rb").fetch("refusals").any?
    end
  end

  PLANTED = ["app/probe.rb:3 Ruby::NoMethod"].freeze

  def test_temporary_readings_do_not_prepare_a_second_check
    app do |dir|
      path = "app/probe.rb"
      project = Sigfactory::ScarpProject.new(dir)
      prepared = []
      project.define_singleton_method(:lines_of_choice) do |file|
        prepared << file.fetch("path")
        super(file)
      end
      read = -> { project.diagnostics([path]).map { |row, _| [row.line, row.id] } }
      assert_equal [[4, "Ruby::NoMethod"]], project.telling({}, in_place: { path => "\n#{RUBY}" }, &read)
      assert_equal [[3, "Ruby::NoMethod"]], project.telling({ path => [] }, &read)
      assert_empty prepared
      assert_empty read.call
      assert_equal [path], prepared
    end
  end

  def test_a_missing_method_on_a_fixed_return_needs_no_second_checker
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal PLANTED, check(dir)
      refute File.exist?(File.join(dir, REFUSALS))
      Probe.write(dir, "sig/box.rbs", BOX)
      assert_empty check(dir)
      plant(dir)
    end
  end

  def test_only_a_final_call_supplies_the_result_of_a_group
    app do |dir|
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      ["(x = 1; box.at(given))", "begin x = 1; box.at(given) end"].each do |receiver|
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given)", receiver))
        assert_equal PLANTED, check(dir), receiver
        refute File.exist?(File.join(dir, REFUSALS)), receiver
      end

      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given)", "(box.at(given); 1)"))
      assert_equal PLANTED, check(dir)
      assert kept(dir).key?("app/probe.rb")
    end
  end

  def test_grouping_keeps_the_result_of_one_expression
    ["(box.at(given))", "begin box.at(given) end"].each do |receiver|
      app do |dir|
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given)", receiver))
        Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
        assert_equal PLANTED, check(dir), receiver
        refute File.exist?(File.join(dir, REFUSALS)), receiver

        Probe.write(dir, "sig/box.rbs", BOX)
        assert_empty check(dir), receiver
        assert kept(dir).key?("app/probe.rb"), receiver
      end
    end
  end

  def test_the_result_of_assigning_a_call_is_the_result_of_the_call
    app do |dir|
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given)", "(value = box.at(given))"))
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal PLANTED, check(dir)
      refute File.exist?(File.join(dir, REFUSALS))

      Probe.write(dir, "sig/box.rbs", BOX)
      check(dir)
      assert kept(dir).key?("app/probe.rb")
    end
  end

  def test_a_local_preserves_a_fixed_result_but_not_a_choice
    app do |dir|
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "value = box.at(given)\n    value.upcase"))
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir)
      refute File.exist?(File.join(dir, REFUSALS))

      Probe.write(dir, "sig/box.rbs", BOX)
      assert_empty check(dir)
      assert_equal [[4, 10, "Ruby::NoMethod"]], kept(dir).fetch("app/probe.rb").fetch("refusals")
    end
  end

  def test_a_block_body_with_a_fixed_result_needs_no_second_checker
    app do |dir|
      calls = BOX.sub("class Box", "class Box\n  def text: () { () -> String } -> String")
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", "box.text { box.at(given) }"))
      Probe.write(dir, "sig/box.rbs", calls.sub("(String) -> String", "(String) -> Integer"))
      assert_equal ["app/probe.rb:3 Ruby::BlockBodyTypeMismatch"], check(dir)
      refute File.exist?(File.join(dir, REFUSALS))

      Probe.write(dir, "sig/box.rbs", calls)
      assert_empty check(dir)
      assert kept(dir).fetch("app/probe.rb").fetch("refusals").any?
    end
  end

  def test_a_local_with_competing_writes_still_asks_the_second_checker
    app do |dir|
      body = "value = box.at(given)\n    value = box.at(given) if given\n    value.upcase"
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal ["app/probe.rb:5 Ruby::NoMethod"], check(dir)
      assert kept(dir).key?("app/probe.rb")
    end
  end

  def test_each_arm_of_a_conditional_has_to_rule_out_another_return
    app do |dir|
      body = "value = given ? box.at(given) : 1\n    value.upcase"
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir)
      refute File.exist?(File.join(dir, REFUSALS))

      Probe.write(dir, "sig/box.rbs", BOX)
      assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir)
      assert File.exist?(File.join(dir, REFUSALS))
    end
  end

  def test_a_fixed_call_on_the_right_of_a_short_circuit_needs_no_second_checker
    %w[|| &&].each do |operator|
      app do |dir|
        body = "value = box.label #{operator} box.at(given)\n    value.upcase"
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
        signatures = BOX.sub("class Box", "class Box\n  def label: () -> String?")
        Probe.write(dir, "sig/box.rbs", signatures.sub("(String) -> String", "(String) -> Integer"))
        assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir), operator
        refute File.exist?(File.join(dir, REFUSALS)), operator

        Probe.write(dir, "sig/box.rbs", signatures)
        expected = operator == "||" ? [] : ["app/probe.rb:4 Ruby::NoMethod"]
        assert_equal expected, check(dir), operator
        assert File.exist?(File.join(dir, REFUSALS)), operator
      end
    end
  end

  def test_a_call_on_the_left_of_a_short_circuit_still_needs_the_second_checker
    %w[|| &&].each do |operator|
      app do |dir|
        body = "value = box.at(given) #{operator} 1\n    value.upcase"
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
        Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
        assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir), operator
        assert File.exist?(File.join(dir, REFUSALS)), operator
      end
    end
  end

  def test_a_choice_in_the_condition_still_needs_the_second_checker
    app do |dir|
      body = "value = box.at(given) ? 1 : 2\n    value.upcase"
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir)
      assert File.exist?(File.join(dir, REFUSALS))
    end
  end

  def test_a_fixed_call_in_a_when_body_or_else_needs_no_second_checker
    ["when 1, 2 then box.at(given) else 'ok'", "when 1 then 'ok' else box.at(given)"].each do |arms|
      app do |dir|
        body = "value = case given; #{arms} end\n    value.upcase"
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
        Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
        assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir), arms
        refute File.exist?(File.join(dir, REFUSALS)), arms

        Probe.write(dir, "sig/box.rbs", BOX)
        assert_empty check(dir), arms
        assert File.exist?(File.join(dir, REFUSALS)), arms
      end
    end
  end

  def test_a_choice_in_a_case_subject_or_when_test_still_needs_the_second_checker
    ["box.at(given); when 1", "given; when 1, box.at(given)"].each do |condition|
      app do |dir|
        body = "value = case #{condition} then 1 else 2 end\n    value.upcase"
        Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", body))
        Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
        assert_equal ["app/probe.rb:4 Ruby::NoMethod"], check(dir), condition
        assert File.exist?(File.join(dir, REFUSALS)), condition
      end
    end
  end

  def test_a_known_argument_needs_no_tree_unless_a_loop_can_change_it
    app do |dir|
      path = "app/probe.rb"
      Probe.write(dir, path, RUBY.sub("box.at(given).upcase", "box.at(1)"))
      project = Sigfactory::ScarpProject.new(dir)
      parsed = []
      project.define_singleton_method(:tree) do |file|
        parsed << file
        super(file)
      end
      assert_equal ["at"], project.calls([path]).map(&:name)
      assert_empty parsed

      Probe.write(dir, path, RUBY.sub("box.at(given).upcase", "box.at(1) while given"))
      assert_equal ["at"], project.calls([path]).map(&:name)
      assert_includes parsed, path
    end
  end

  def test_a_clean_file_needs_no_tree_until_its_untyped_calls_are_requested
    app do |dir|
      path = "app/probe.rb"
      Probe.write(dir, path, RUBY.sub("box.at(given).upcase", "given.upcase"))
      project = Sigfactory::ScarpProject.new(dir)
      parsed = []
      project.define_singleton_method(:tree) do |file|
        parsed << file
        super(file)
      end
      assert_empty project.diagnostics([path])
      assert_equal ["upcase"], project.calls([path]).map(&:name)
      assert_empty parsed
      rows = project.diagnostics([path], untyped: true)
      assert_equal [3], rows.map { |row, _| row.line }
      assert_includes parsed, path
    end
  end

  def test_a_kept_answer_stands_until_something_it_was_said_about_changes
    app do |dir|
      assert_equal [], check(dir)
      plant(dir)
      # Another Ruby file says nothing about this one.
      Probe.write(dir, "app/other.rb", "class Other\n  # more\nend\n")
      assert_equal PLANTED, check(dir)

      { "sig/box.rbs" => "#{BOX}\n", LIBRARY => "class LanternLedger\n  def total: () -> Integer\nend\n",
        "Steepfile" => "#{STEEPFILE}# more\n", "app/probe.rb" => RUBY.sub("given)\n", "given) \n") }.each do |path, text|
        before = File.read(File.join(dir, path))
        Probe.write(dir, path, text)
        assert_equal [], check(dir), path
        Probe.write(dir, path, before)
        assert_equal [], check(dir)
        plant(dir)
        assert_equal PLANTED, check(dir)
      end

      # A note sigfactory adds from the facts is in the text Steep reads.
      assert_equal [], check(dir) { _1.unsaved_at("app/probe.rb" => { 2 => "::Probe" }) }
    end
  end

  # The other overload answers no upcase any more, so the refusal is right.
  def test_a_changed_signature_brings_a_refusal_back
    app do |dir|
      assert_equal [], check(dir)
      Probe.write(dir, "sig/box.rbs", BOX.sub("-> String", "-> Float"))
      assert_equal PLANTED, check(dir)
      assert_equal PLANTED, check(dir)
    end
  end

  def test_diagnostic_order_keeps_an_answer_but_a_changed_severity_drops_it
    app do |dir|
      assert_equal [], check(dir)
      plant(dir)
      reversed = check(dir) do |project|
        config = project.instance_variable_get(:@steep).targets.first.code_diagnostics_config
        config.replace(config.to_a.reverse.to_h)
      end
      assert_equal PLANTED, reversed

      changed = check(dir) do |project|
        config = project.instance_variable_get(:@steep).targets.first.code_diagnostics_config
        config[Steep::Diagnostic::Ruby::NoMethod] = :hint
      end
      assert_equal [], changed
    end
  end

  def test_a_file_that_is_gone_is_forgotten_and_one_not_asked_about_stays
    app do |dir|
      %w[second third].each { |name| Probe.write(dir, "app/#{name}.rb", RUBY) }
      assert_equal [], check(dir)
      File.delete(File.join(dir, "app/third.rb"))
      Probe.write(dir, "app/second.rb", "# more\n#{RUBY}")
      assert_equal [], check(dir, ["app/second.rb"])
      assert_equal %w[app/probe.rb app/second.rb], kept(dir).keys.sort
    end
  end

  def test_an_absolute_declaration_without_a_space_can_add_an_overload
    app do |dir|
      Probe.write(dir, "app/probe.rb", RUBY.sub("box.at(given).upcase", CompactOverload::CALL))
      Probe.write(dir, "sig/box.rbs", BOX.sub("(String) -> String", "(String) -> Integer"))
      assert_equal PLANTED, check(dir)
      Probe.write(dir, "sig/side.rbs", CompactOverload::SIDE)
      assert_empty check(dir)
      Probe.write(dir, "sig/side.rbs", CompactOverload::SIDE.sub("class::", "class ::"))
      assert_empty check(dir)
    end
  end

  def test_a_file_that_cannot_be_read_is_written_again
    app do |dir|
      ["{", "[]", '{"app/probe.rb":1}'].each do |text|
        Probe.write(dir, REFUSALS, text)
        assert_equal [], check(dir)
      end
      plant(dir)
      assert_equal PLANTED, check(dir)
      assert_equal "*\n", File.read(File.join(dir, ".sigfactory/cache/.gitignore"))
    end
  end
end
