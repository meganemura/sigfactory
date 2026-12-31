# frozen_string_literal: true

require "test_helper"

# SIGFACTORY_SCARP_FLAGS turns on the flags of scarp that a user does not
# get: a name that scarp does not know stops the run, since its numbers
# would be kept as ones with the flag.
class ScarpFlagsTest < Minitest::Test
  Project = Sigfactory::ScarpProject

  # A scarp whose usage names these flags.
  def with_usage(*flags)
    own = Project.method(:flags)
    Project.define_singleton_method(:flags) { "usage: scarp check [#{flags.join("] [")}]" }
    yield
  ensure
    Project.define_singleton_method(:flags, own)
  end

  def test_nothing_is_on_unless_the_switch_asks
    with_usage("--split-arguments") do
      assert_equal [], Project.extensions(nil)
      assert_equal [], Project.extensions("")
    end
  end

  def test_all_is_each_flag_that_the_installed_scarp_knows
    with_usage("--with-fixes", "--split-arguments") { assert_equal %w[--split-arguments], Project.extensions("all") }
    with_usage("--with-fixes") { assert_equal [], Project.extensions("all") }
    with_usage("--pattern-writes") { assert_equal ["--pattern-writes"], Project.extensions("all") }
    with_usage(*Project::EXTENSIONS) { assert_equal Project::EXTENSIONS, Project.extensions("all") }
  end

  def test_a_list_turns_on_what_it_names
    with_usage(*Project::EXTENSIONS) { assert_equal %w[--narrow-ivars --split-arguments], Project.extensions("--narrow-ivars,--split-arguments") }
  end

  def test_past_nil_needs_a_request_and_a_checker_that_supports_it
    with_usage("--past-nil") do
      assert_empty Project.extensions(nil)
      assert_equal ["--past-nil"], Project.extensions("--past-nil")
      assert_equal ["--past-nil"], Project.extensions("all")
    end
    with_usage("--split-arguments") do
      assert_equal ["--split-arguments"], Project.extensions("all")
      assert_raises(Project::UnknownFlag) { Project.extensions("--past-nil") }
    end
  end

  def test_past_nil_keeps_the_nil_error_and_finds_a_misspelling_after_it
    skip "scarp is not installed" unless Project.available?
    unless Project.flags.include?("--past-nil")
      assert_raises(Project::UnknownFlag) { Project.extensions("--past-nil") }
      return
    end

    Dir.mktmpdir do |dir|
      Probe.write(dir, "Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
      Probe.write(dir, "app/desk.rb", "class Desk\n  def show(text) = text.strip.upcsae\nend\n")
      Probe.write(dir, "sig/desk.rbs", "class Desk\n  def show: (String?) -> untyped\nend\n")
      project = Project.new(dir)
      project.instance_variable_set(:@extensions, Project.extensions("--past-nil"))
      before = project.diagnostics.map { |row, _| row.message }
      assert_equal 1, before.size
      assert_includes before.first, "strip"
      project.extended
      after = project.diagnostics.map { |row, _| row.message }
      assert_equal 2, after.size
      assert_includes after, before.first
      assert after.any? { _1.include?("upcsae") }
    end
  end

  def test_pattern_writes_only_changes_checks_that_request_it
    skip "scarp is not installed" unless Project.available?
    flag = "--pattern-writes"
    unless Project.flags.include?(flag)
      refute_includes Project.extensions("all"), flag
      assert_raises(Project::UnknownFlag) { Project.extensions(flag) }
      return
    end

    assert_includes Project.extensions("all"), flag
    refute_includes Project.extensions(nil), flag
    Dir.mktmpdir do |dir|
      Probe.write(dir, "Steepfile", "target :app do\n  signature 'sig'\n  check 'app'\nend\n")
      Probe.write(dir, "app/desk.rb", <<~RUBY)
        class Desk
          def text
            value = 1
            "text" => value
            value.upcase
          end
          def number
            value = "text"
            1 => value
            value.upcase
          end
          def indirect
            value = "text"
            1 => value
            send(:eval, "value = 'text'")
            value.upcase
          end
          def first
            1 => value
            ["text", value].first.upcase
          end
        end
      RUBY
      Probe.write(dir, "sig/desk.rbs", "class Desk\n  def text: () -> untyped\n  def number: () -> untyped\n  def indirect: () -> untyped\n  def first: () -> untyped\nend\n")
      project = Project.new(dir)
      project.instance_variable_set(:@extensions, Project.extensions(flag))
      assert_equal [[5, "Ruby::NoMethod"]], project.diagnostics.map { |row, _| [row.line, row.id] }
      project.extended
      assert_equal [[10, "Ruby::NoMethod"]], project.diagnostics.map { |row, _| [row.line, row.id] }
    end
  end

  # What the runs of scarp are given, one run for each thing asked.
  def test_only_what_is_reported_reads_a_flag
    skip "scarp is not installed" unless Project.available?

    Dir.mktmpdir do |dir|
      { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/one.rb" => "class One\nend\n", "sig/one.rbs" => "class One\nend\n" }.each { |path, text| Probe.write(dir, path, text) }
      project = Project.new(dir)
      project.instance_variable_set(:@extensions, ["--split-arguments"])
      ran = [] #: Array[Array[String]]
      own = project.method(:check_text)
      project.define_singleton_method(:check_text) { |changed, args| ran << (args & Project::EXTENSIONS) && own.call(changed, args) }
      project.exact_joins(true)
      project.results
      # The rounds decide the last types with the joins off again.
      project.exact_joins(false)
      project.diagnostics
      assert_equal [[], []], ran
      project.extended
      project.diagnostics
      assert_equal [[], [], ["--split-arguments"]], ran
    end
  end

  # `same` is typed after the rounds, where the joins are off again, and with
  # --narrow-values the check refuses the division there. The same goes for
  # a call that no overload takes for a whole union.
  def test_no_flag_moves_a_written_type
    skip "scarp is not installed" unless Project.available?

    source = <<~RUBY
      class Desk
        def same(x) = x
        def divide
          n = same(3)
          n / 0
        end
        def pick(c, y) = rand(c ? (y..y) : 3)
        def rebound
          value = 1
          "text" => value
          value
        end
      end
    RUBY
    written = ["", "all"].map do |value|
      before = ENV.fetch("SIGFACTORY_SCARP_FLAGS", nil)
      ENV["SIGFACTORY_SCARP_FLAGS"] = value
      Dir.mktmpdir do |dir|
        { "desk.gemspec" => "Gem::Specification.new { |s| s.name = %(desk) }\n", "lib/desk.rb" => source,
          "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" }.each { |path, text| Probe.write(dir, path, text) }
        status, _, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, err
        Dir.glob("sig/sigfactory/**/*.rbs", base: dir).sort.map { File.read(File.join(dir, _1)) }.join
      end
    ensure
      ENV["SIGFACTORY_SCARP_FLAGS"] = before
    end
    assert_includes written.first, "def same: [Value] (Value x)"
    assert_equal(*written)
  end

  def test_a_flag_that_scarp_does_not_know_stops
    with_usage("--split-arguments") do
      error = assert_raises(ArgumentError) { Project.extensions("--split-arguments,--narrow-ivars") }
      assert_equal "SIGFACTORY_SCARP_FLAGS names --narrow-ivars, which this scarp does not know; it knows --split-arguments", error.message
      assert_raises(ArgumentError) { Project.extensions("--split-argument") }
      error = assert_raises(Project::UnknownFlag) { Project.extensions("--bad\nflag") }
      refute_includes error.message, "\n"
      bad = "--split-arguments,--bad\xFF"
      error = assert_raises(Project::UnknownFlag) { Project.extensions(bad) }
      assert_includes error.message, '"--bad\xFF"'
    end
  end

  def test_check_reports_an_unknown_flag_without_a_backtrace
    skip "scarp is not installed" unless Project.available?

    Dir.mktmpdir do |dir|
      Probe.write(dir, "desk.gemspec", "")
      Probe.write(dir, "lib/desk.rb", "class Desk; end\n")
      Probe.write(dir, "Steepfile", "target :lib do\n  check \"lib\"\nend\n")
      before = ENV["SIGFACTORY_SCARP_FLAGS"]
      begin
        ENV["SIGFACTORY_SCARP_FLAGS"] = "--split-argument"
        status, out, err = Shop.sigfactory(dir, "check", "--json", "--no-baseline")
        assert_equal 2, status, err
        assert_empty out
        refute_path_exists File.join(dir, Sigfactory::Workspace::SIGNATURES)
        refute_path_exists File.join(dir, Sigfactory::Workspace::RESULTS)
        assert_match(/\Asigfactory: SIGFACTORY_SCARP_FLAGS names --split-argument, .*\n\z/, err)

        ENV["SIGFACTORY_SCARP_FLAGS"] = "--bad\xFF".b
        status, out, err = Shop.sigfactory(dir, "check", "--frozen", "--json", "--no-baseline")
        assert_equal 2, status, err
        assert_empty out
        assert_includes err, '"--bad\xFF"'
        assert_equal 1, err.lines.size
      ensure
        ENV["SIGFACTORY_SCARP_FLAGS"] = before
      end
    end
  end

  def test_untyped_answers_is_passed_only_when_requested
    skip "scarp is not installed" unless Project.available? && Project.untyped_answers_supported?

    Dir.mktmpdir do |dir|
      { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/one.rb" => "class One\nend\n", "sig/one.rbs" => "class One\nend\n" }.each { |path, text| Probe.write(dir, path, text) }
      project = Project.new(dir)
      ran = [] #: Array[Array[String]]
      own = project.method(:check_text)
      project.define_singleton_method(:check_text) { |changed, args| ran << args.select { _1.start_with?("--untyped-answers=") } && own.call(changed, args) }
      project.untyped_answers({ "present?" => "bool", "nil?" => "bool" })

      project.instance_variable_set(:@extensions, ["--split-arguments"])
      project.diagnostics
      assert_equal [[]], ran

      project.extended
      project.diagnostics
      assert_equal [[], []], ran

      project.exact_joins(true)
      project.results
      assert_equal [[], [], ["--untyped-answers=present?:bool,nil?:bool"]], ran

      project.exact_joins(false)
      project.instance_variable_set(:@extensions, ["--untyped-answers"])
      project.reread
      project.diagnostics
      assert_equal [[], [], ["--untyped-answers=present?:bool,nil?:bool"], ["--untyped-answers=present?:bool,nil?:bool"]], ran
    end
  end

  def test_decisions_round_trip_untyped_answers
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      saved = Sigfactory::Results::Decisions.new(methods: [], variables: [], parameters: [], untyped_answers: { "present?" => "bool", "==" => "bool?" })
      workspace.send(:write_decisions, "k", saved)
      assert_equal({ "present?" => "bool", "==" => "bool?" }, workspace.send(:decisions, "k")&.untyped_answers)

      path = File.join(dir, Sigfactory::Workspace::RESULTS)
      raw = JSON.parse(File.read(path))
      assert_equal({ "present?" => "bool", "==" => "bool?" }, raw["untyped_answers"])

      raw.delete("untyped_answers")
      File.write(path, JSON.generate(raw))
      assert_equal({}, workspace.send(:decisions, "k")&.untyped_answers)

      raw["untyped_answers"] = { "present?" => 123 }
      File.write(path, JSON.generate(raw))
      assert_nil workspace.send(:decisions, "k")
    end
  end

  def test_check_uses_saved_untyped_answers_only_with_flag
    skip "scarp is not installed" unless Project.available? && Project.untyped_answers_supported?

    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "app/models/answer_probe.rb", <<~RUBY)
        class AnswerProbe
          def check = JSON.parse("{}").present?.unknown
        end
      RUBY
      before = ENV.fetch("SIGFACTORY_SCARP_FLAGS", nil)
      begin
        ENV["SIGFACTORY_SCARP_FLAGS"] = ""
        _, out_off, err_off = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/answer_probe.rb")
        results = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::RESULTS)))
        assert_equal "bool", results.dig("untyped_answers", "present?"), results["untyped_answers"].inspect
        refute_includes out_off, "unknown", out_off + err_off

        ENV["SIGFACTORY_SCARP_FLAGS"] = "--untyped-answers"
        status_on, out_on, err_on = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/answer_probe.rb")
        assert_equal 1, status_on, out_on + err_on
        assert_includes out_on, "unknown", out_on + err_on
      ensure
        ENV["SIGFACTORY_SCARP_FLAGS"] = before
      end
    end
  end
end
