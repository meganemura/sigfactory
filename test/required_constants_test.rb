# frozen_string_literal: true

require "test_helper"

# A file that requires a gem the boot leaves out has the gem's constants
# below the require. The shop's bundle holds rspec-mocks in its test group,
# which its boot in development does not load.
class RequiredConstantsTest < Minitest::Test
  FACTS = Shop.facts.with(required_constants: { "stamps" => ["Stamps", "Stamps::Red"], "paper" => ["Paper"], "ink" => [] })

  # The names at which a constant the checker cannot find is left out, each
  # with its line.
  def brought(text, others = {})
    required = Sigfactory::RequiredConstants.new(FACTS, -> { { "db/seeds.rb" => text, **others } }) { |path| text if path == "db/seeds.rb" }
    text.lines.each.with_index(1).flat_map do |line, number|
      line.enum_for(:scan, /[A-Z]\w*/).filter_map do |name|
        at = Regexp.last_match.begin(0)
        unknown = Sigfactory::Diagnostic.new(path: "db/seeds.rb", line: number, column: at, severity: "warning", id: "Ruby::UnknownConstant",
                                             message: "Cannot find the declaration of constant: `#{name}`", model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
        refute required.brought?(unknown.with(id: "Ruby::NoMethod"))
        refute required.brought?(unknown.with(path: "app/models/order.rb"))
        "#{number} #{name}" if required.brought?(unknown)
      end
    end
  end

  def test_a_require_brings_its_constants_to_the_lines_below_it
    assert_equal ["2 Stamps", "4 Stamps", "4 Red"], brought("require \"stamps\"\nStamps.new\nPaper.new\nx = [Stamps::Red.new]\n")
    assert_empty brought("Stamps.new\nrequire \"stamps\"\n"), "it stands above the require"
    assert_empty brought("require \"stamps\"\nStamps::Rde.new\nStmaps.new\n"), "misspelled"
    assert_empty brought("require \"ink\"\nStamps.new\nInk.new\n"), "another file's constants, and one that brings none"
  end

  def test_only_a_literal_require_at_the_top_counts
    ["require \"stamps\" if ENV[\"RED\"]", "def load = require(\"stamps\")", "name = \"stamps\"; require name", "loader.require \"stamps\"", "require_relative \"stamps\"",
     "begin\n  require \"stamps\"\nrescue LoadError\nend"].each do |line|
      assert_empty brought("#{line}\nStamps.new\n"), line
    end
  end

  # What takes a constant away, or gives its name to something else, may
  # run between the require and the use, wherever the app writes it.
  def test_a_constant_the_app_may_change_keeps_its_finding
    ["Object.send(:remove_const, :Stamps)", "Object.class_eval { remove_const(\"Stamps\") }", "Object.__send__(\"remove\\x5fconst\", :Stamps)", "Object.const_set(:Stamps, nil)",
     "Object.send(:remove_const, name)", "wipe(:remove_const)", "eval(\"Object.send(:remove_const, :Stamps)\")", "alias wipe remove_const", "Stamps = nil", "Stamps ||= nil",
     "Stamps, Other = nil", "Object::Stamps = nil"].each do |change|
      assert_empty brought("require \"stamps\"\n#{change}\nStamps::Red.new\n").grep(/\A3/), change
      assert_empty brought("require \"stamps\"\nStamps::Red.new\n", "lib/wipe.rb" => "def wipe = 1\n#{change.start_with?("alias") ? "class Module; #{change}; end" : change}\n"), "elsewhere: #{change}"
    end
    assert_empty brought("require \"stamps\"\nStamps.send(:remove_const, :Red)\nStamps::Red.new\n").grep(/\A3/), "a constant under it"
  end

  # A call of the file by a name, or of a text, that the file does not give
  # may be such a change.
  def test_a_call_the_file_does_not_name_keeps_the_finding
    ["Object.send(name, :Stamps)", "Object.send(\"remove_\" + \"const\", :Stamps)", "Object.send(\"remove_\#{word}\", :Stamps)", "eval(text)", "Object.class_eval(&block)", "Object.send(:send, name, :Stamps)",
     "%i[send].each { Object.public_send(_1, name, :Stamps) }", "wipe = Object.method(name)"].each do |change|
      assert_empty brought("require \"stamps\"\n#{change}\nStamps.new\n"), change
    end
    ["Object.send(\"remove_\" + \"const\", :Stamps)", "Object.send(\"remove_\#{word}\", :Stamps)", "Object.send(\"\#{word}_const\", :Stamps)", "Object.send([\"const\", \"set\"].join(\"_\"), :Stamps, 1)"].each do |text|
      assert_empty brought("require \"stamps\"\nStamps.new\n", "lib/wipe.rb" => text), "elsewhere: #{text}"
    end
    assert_equal ["2 Stamps"], brought("require \"stamps\"\nStamps.new\n", "lib/print.rb" => "order.public_send(name)")
  end

  def test_a_change_of_another_constant_takes_nothing
    ["Object.send(:remove_const, :Paper)", "Paper = 1", "Paper.print(\"\\xff\")", "Stamps.send(:print, name)", "Stamps.configure { |stamps| stamps.ink = 1 }", "Stamps.class_eval { def print = 1 }"].each do |text|
      assert_includes brought("require \"stamps\"\n#{text}\nStamps.new\n"), "3 Stamps", text
      assert_equal ["2 Stamps"], brought("require \"stamps\"\nStamps.new\n", "lib/other.rb" => text), text
    end
  end

  def test_the_booted_shop_says_which_constants_a_seed_file_brings
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_db = true\n", mode: "a")
      File.write(File.join(dir, "db/seeds.rb"), <<~RUBY)
        require "rspec/mocks"
        require "sigfactory_has_no_such_file"

        RSpec::Mocks.space
        RSpec::Moks.space
        RSpc.configure
      RUBY
      File.write(File.join(dir, "app/models/mocked.rb"), "class Mocked\n  def space = RSpec::Mocks.space\nend\n")
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.grep(/constant/).map { "#{_1[/\A[^:]+:\d+/]} #{_1[/constant: `(\w+)`/, 1]}" }
      assert_equal ["app/models/mocked.rb:2 RSpec", "db/seeds.rb:5 RSpec", "db/seeds.rb:6 RSpc"], found, out

      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_equal [["RSpec::Mocks"], []], facts.required_constants.values_at("rspec/mocks", "sigfactory_has_no_such_file")
    end
  end
end
