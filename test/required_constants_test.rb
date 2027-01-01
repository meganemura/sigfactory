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

  def test_the_tasks_bring_the_classes_at_the_top_of_their_files
    tasks = { "lib/tasks/seed.rake" => "class Sower\n  Row = 1\n  module Field; end\nend\nnamespace(:seed) { task(:run) { Sower.new } }\n", "script/sow.rake" => "class Reaper; end\n" }
    ["Rails.application.load_tasks", "::Rails.application.load_tasks"].each do |load|
      assert_equal ["2 Sower", "3 Sower", "3 Field"], brought("#{load}\nSower.new\n1.times { Sower::Field }\n", tasks), load
    end
    assert_empty brought("Rails.application.load_tasks\nSwoer.new\nReaper.new\nSower::Filed\n", tasks).reject { _1.end_with?(" Sower") }
    assert_empty brought("Sower.new\nRails.application.load_tasks\n", tasks), "above"
    assert_empty brought("before { Rails.application.load_tasks }\nSower.new\n", tasks), "a block"
    assert_empty brought("Other.load_tasks\nSower.new\n", tasks)
    assert_empty brought("Rails.application.load_tasks\nSower.new\n", tasks.merge("lib/wipe.rb" => "Object.send(:remove_const, :Sower)"))
  end

  def test_a_name_in_a_class_may_be_another_constant
    ["module Seed\n  module Stamps; end\n  Stamps::Red.new\nend", "class Seed < Base\n  def run = Stamps.new\nend", "class << self\n  Stamps.new\nend"].each do |text|
      assert_empty brought("require \"stamps\"\n#{text}\n"), text
    end
    assert_equal ["3 Stamps", "3 Red"], brought("require \"stamps\"\nmodule Seed\n  ::Stamps::Red.new\nend\n")
    assert_equal ["2 Stamps", "3 Stamps"], brought("require \"stamps\"\n::Stamps.new\n1.times { Stamps.new }\n")
  end

  # What takes a constant away, or gives its name to something else, may
  # run between the require and the use, wherever the app writes it.
  def test_a_constant_the_app_may_change_keeps_its_finding
    ["Object.send(:remove_const, :Stamps)", "Object.class_eval { remove_const(\"Stamps\") }", "Object.__send__(\"remove\\x5fconst\", :Stamps)", "Object.const_set(:Stamps, nil)",
     "Object.send(:remove_const, name)", "wipe(:remove_const)", "eval(\"Object.send(:remove_const, :Stamps)\")", "alias wipe remove_const", "Stamps = nil", "Stamps ||= nil",
     "Stamps, Other = nil", "Object::Stamps = nil", "Object.private_constant :Stamps", "Object.private_constant(:Paper, \"Stamps\")", "Object.private_constant(*names)",
     "Object.autoload(:Stamps, \"nothing\")", "hide(%w[Stamps])", "Object.send(\"private_\" + \"constant\", :Stamps)"].each do |change|
      assert_empty brought("require \"stamps\"\n#{change}\nStamps::Red.new\n").grep(/\A3/), change
      assert_empty brought("require \"stamps\"\nStamps::Red.new\n", "lib/wipe.rb" => "def wipe = 1\n#{change.start_with?("alias") ? "class Module; #{change}; end" : change}\n"), "elsewhere: #{change}"
    end
    assert_empty brought("require \"stamps\"\nStamps.send(:remove_const, :Red)\nStamps::Red.new\n").grep(/\A3/), "a constant under it"
  end

  # The constant is there only where `require` is Ruby's own and finds the
  # gem's file.
  def test_a_require_that_the_app_may_answer_keeps_the_finding
    ["def self.require(feature) = false", "def require(feature)\n  super\nend", "define_method(:require) { |feature| false }", "alias require puts", "alias_method \"require\", :puts",
     "$LOADED_FEATURES << \"stamps.rb\"", "$\" << \"stamps.rb\"", "class_eval \"def require(feature) = false\""].each do |change|
      assert_empty brought("#{change}\nrequire \"stamps\"\nStamps.new\n"), change
      assert_empty brought("require \"stamps\"\nStamps.new\n", "lib/load.rb" => "class Load\n#{change}\nend\n"), "elsewhere: #{change}"
    end
    assert_empty brought("define_singleton_method(name) { |_| false }\nrequire \"stamps\"\nStamps.new\n")
    assert_empty brought("require \"stamps\"\nStamps.new\n", "lib/stamps.rb" => "")
    { "Gemfile" => "gem \"stamps\", require: false\n", "app/controllers/orders_controller.rb" => "class OrdersController\n  def order = params.require(:order)\nend\n",
      "lib/other_stamps.rb" => "require 'ink'\nrequire(\"paper\")\n" }.each do |path, text|
      assert_equal ["2 Stamps"], brought("require \"stamps\"\nStamps.new\n", path => text), path
    end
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
    ["Object.send(:remove_const, :Paper)", "Paper = 1", "pin \"tom-remove\"", "Paper.print(\"\\xff\")", "Stamps.send(:print, name)", "Stamps.configure { |stamps| stamps.ink = 1 }", "Stamps.class_eval { def print = 1 }"].each do |text|
      assert_includes brought("require \"stamps\"\n#{text}\nStamps.new\n"), "3 Stamps", text
      assert_equal ["2 Stamps"], brought("require \"stamps\"\nStamps.new\n", "lib/other.rb" => text), text
    end
  end

  # A constant the file writes at its top is there below the assignment.
  def test_a_file_has_the_constants_it_writes_at_its_top
    assert_equal ["1 LIMITS", "2 LIMITS", "3 LIMITS", "4 LIMITS"], brought("LIMITS = %w[a b]\nLIMITS.each { |limit| p LIMTS, limit }\ndef limit = LIMITS.first\n::LIMITS.size\nOTHER.size\n")
    assert_equal ["1 A", "1 B", "2 C", "3 D", "3 E", "4 A", "4 B", "4 C", "4 D", "4 E"], brought("A, B = 1, 2\nC ||= 3\nD = E = 4\np A, B, C, D, E\n")
    assert_equal ["1 LIMIT", "2 LIMIT", "3 LIMIT"], brought("LIMIT = 1\nLIMIT = 2\np LIMIT\n", "spec/other_spec.rb" => "LIMIT = 3\nOrder.new.public_send(name)\n"), "written again"
  end

  def test_a_name_the_assignment_does_not_show_keeps_its_finding
    { "above it" => "p LIMIT\ndef limit = LIMIT\nLIMIT = 1\n", "in its own value" => "LIMIT = [LIMIT, 1]\n", "asked of a value" => "LIMIT = 1\nLIMIT::Red\n::LIMIT::Red\nObject.new::LIMIT\n",
      "asked of a class" => "LIMIT = 1\nself.class::LIMIT\nString::LIMIT\n" }.each do |why, text|
      assert_equal ["LIMIT"], brought(text).map { _1.split.last }, why
    end
    { "under a condition" => "LIMIT = 1 if ENV[\"LIMIT\"]\np LIMIT\n", "in a rescue" => "begin\n  LIMIT = Integer(\"a\")\nrescue ArgumentError\nend\np LIMIT\n", "in a class" => "class Seed\n  LIMIT = 1\nend\np LIMIT\n",
      "in a block" => "names.each { LIMIT = 1 }\np LIMIT\n", "by an operator that reads it" => "LIMIT &&= 1\np LIMIT\n" }.each do |why, text|
      assert_empty brought(text), why
    end
    assert_equal ["1 LIMIT"], brought("LIMIT = 1\nclass Seed < BasicObject\n  def limit = LIMIT\nend\n"), "a class may not reach the top"
    assert_empty brought("p LIMIT\n", "spec/limit_spec.rb" => "LIMIT = 1\n"), "another file's"
  end

  def test_a_written_constant_the_app_may_take_away_keeps_its_finding
    ["Object.send(:remove_const, :LIMIT)", "Object.send(:remove_const, name)", "Object.private_constant(\"LIMIT\")"].each do |change|
      assert_empty brought("LIMIT = 1\n#{change}\np LIMIT\n"), change
      assert_empty brought("LIMIT = 1\np LIMIT\n", "lib/wipe.rb" => change), "elsewhere: #{change}"
    end
    assert_empty brought("LIMIT = 1\nObject.send(name, :LIMIT)\np LIMIT\n")
    assert_equal ["1 LIMIT", "2 LIMIT"], brought("LIMIT = 1\np LIMIT\n", "lib/wipe.rb" => "Object.send(:remove_const, :OTHER)")
  end

  # Ruby finds a constant of the singleton class from the code of the body
  # of `class << self` alone.
  def test_the_body_of_a_singleton_class_has_the_constants_it_writes
    body = "class Seed\n  class << self\n    def small?(n) = n < LIMIT\n    private\n      LIMIT = 3\n      def big?(n) = n > LIMIT || n > LIMTI\n  end\nend\n"
    assert_equal ["5 LIMIT", "6 LIMIT"], brought(body), "a def above may run before"
    assert_equal ["3 LIMIT"], brought("class Seed\n  class << self\n    LIMIT = 1\n  end\n  def limit = LIMIT\n  def self.limit = LIMIT\n  p LIMIT\nend\np LIMIT\n"), "the code around the body"
    assert_equal ["2 A", "2 B", "3 A"], brought("class << self\n  A = B = 1\n  def a = [A, A::B, ::A]\nend\n"), "asked of a value, and from the root"
    { "read above" => "class << self\n  p LIMIT\n  LIMIT = 1\nend\n", "in its own value" => "class << self\n  LIMIT = [LIMIT]\nend\n",
      "a call between" => "class << self\n  def limit = LIMIT\n  Seed.limit\n  LIMIT = 1\nend\n", "a value that calls" => "class << self\n  def limit = LIMIT\n  LIMIT = Seed.limit + 1\nend\n" }.each do |why, text|
      assert_equal ["LIMIT"], brought(text).grep(/LIMIT/).map { _1.split.last }, why
    end
    assert_empty brought("class << self\n  LIMIT = 1 if ENV[\"A\"]\n  def limit = LIMIT\nend\n"), "under a condition"
    assert_empty brought(body, "lib/wipe.rb" => "Seed.singleton_class.send(:remove_const, :LIMIT)")
  end

  def test_the_word_remove_alone_names_no_change
    body = "Limits = 3\np Limits\n"
    ["call(:remove)", "describe(\"stock remove\") { 1 }"].each { assert_includes brought(body, "test/a_test.rb" => _1), "2 Limits", _1 }
    ["Object.send(\"remove\" + \"_const\", name)", "Object.send(\"remove_\" + rest, name)"].each { refute_includes brought(body, "test/a_test.rb" => _1), "2 Limits", _1 }
  end

  # `Struct.new("Limits", :low)` writes Struct::Limits alone.
  def test_the_name_handed_to_a_struct_writes_another_constant
    body = ->(value) { "class Seed\n  class << self\n    Limits = #{value}\n    def limits = Limits.new(1)\n  end\nend\n" }
    ["Struct.new(\"Limits\", :low)", "::Struct.new(\"Limits\", :low) { def high = low }"].each { assert_includes brought(body.(_1)), "4 Limits", _1 }
    ["Other.new(\"Limits\", :low)", "Struct.new(\"Low\", \"Limits\")", "Struct.nwe(\"Limits\")"].each { refute_includes brought(body.(_1)), "4 Limits", _1 }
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

        LIMITS = [1, 2]
        LIMITS.each { |limit| puts limit }
        LIMTS.each { |limit| puts limit }
      RUBY
      File.write(File.join(dir, "app/models/mocked.rb"), "class Mocked\n  def space = RSpec::Mocks.space\nend\n")
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.grep(/constant/).map { "#{_1[/\A[^:]+:\d+/]} #{_1[/constant: `(\w+)`/, 1]}" }
      assert_equal ["config/routes.rb:4 OrdersController", "app/models/mocked.rb:2 RSpec", "db/seeds.rb:5 RSpec", "db/seeds.rb:6 RSpc", "db/seeds.rb:10 LIMTS"], found, out

      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_equal [["RSpec::Mocks"], []], facts.required_constants.values_at("rspec/mocks", "sigfactory_has_no_such_file")
    end
  end
end
