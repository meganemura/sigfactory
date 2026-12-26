# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/library_calls"
require "sigfactory/reflect"
require "sigfactory/workspace"

# What the calls of a library's text pass to a class method of the app.
class LibraryCallsTest < Minitest::Test
  def passed(text, owners = ["Page"]) = Sigfactory::LibraryCalls.in(text, { "load" => owners }, Set["Object"]).fetch("load", [])

  def test_a_call_gives_the_symbols_it_writes_by_place
    { "x.load" => [[]], "x.class.load(rows, :last)" => [[nil, "last"]], "x&.load(rows, side)" => [[nil, nil]], "x.load rows, \"last\"" => [[nil, nil]],
      "x.send(:load, rows, :last)" => [[nil, "last"]], "x.try(\"load\", rows)" => [[nil]], "x.send(\"lo\#{y}\", rows)" => [[nil]],
      # Keywords are one more argument of a method that takes none.
      "x.load(rows, by: 1)" => [[nil], [nil, nil]] }.each { |text, found| assert_equal found, passed(text), text }
  end

  def test_a_call_that_may_pass_any_number
    ["x.load(*all)", "def go(...) = x.load(...)", "x.method(:load)", "x.map(&:load)", "x.class_eval(\"load(1)\")", "x.send(:load, *all)",
     "def load(*all)\n  all << 1\n  x.load(*all)\nend", "def load(row, *all) = x.load(*all)", "def load(row, *all) = x.load(1, *all)", "def load(*all) = x.load(*all, by: 1)"].each { assert_equal [nil], passed(_1), _1 }
  end

  # `send(:public_send, :load, row)` runs load with row.
  def test_a_name_that_one_send_hands_to_another
    { "x.send(:public_send, :load, rows, :last)" => [[nil, "last"]], "x.class.send(:__send__, :try, \"load\", :last)" => [["last"]], "x.send(*[:public_send, :load, rows])" => [[nil]],
      "x.send(:method, :load)" => [nil], "x.send(:class_eval, \"load(1)\")" => [nil], "x.send(:puts, :load)" => [],
      # The name that is computed may be a send's, which takes the next one.
      "x.send(name, :load, rows)" => [nil, ["load", nil]], "x.send(:public_send, name, :load)" => [nil, ["load"]], "x.send(name, rows)" => [] }.each { |text, found| assert_equal found, passed(text), text }
  end

  # A callable of a send, a macro, and a fold run the name where no call shows it.
  def test_a_name_that_runs_where_no_call_stands
    ["x.method(:public_send).call(:load, row)", "[[x, :load]].each(&:send)", "[x, :load].reduce(:public_send)", "Kernel.instance_method(:method).bind_call(x, :load)", "x.send(:method, :send).(\"load\")",
     "delegate :load, to: :page", "def_delegators :@page, :size, :load", "[x, rows].inject(:load)", "x.singleton_class.alias_method(:go, :load)", "class << x; alias go load; end", "x.class_eval { alias_method :go, 'load' }", "x.to_enum(:load, rows)"].each { assert_equal [nil], passed(_1), _1 }
    ["x.method(:public_send).call(name, row)", "x.respond_to?(:load)", "module Store; alias_method :read, :load; alias read load; end", "class_methods { def load(row) = row; alias read load; alias_method :go, :load }", "module Store; class_methods { alias_method :go, :load }; end", "x.singleton_class.alias_method(:load, :go)", "Kernel.instance_method(:method).bind_call(x, name)\ngo([:load, row])", "rows.map(&:method)\ngo(:load)", "defaults :load, mode: 1", "delegate :size, to: :load"].each { assert_empty passed(_1), _1 }
  end

  # A gem's own data may be no valid text.
  def test_a_string_of_other_bytes
    assert_empty passed("TABLE = \"\\xff load \\xfe\"")
    assert_equal [[nil]], passed("TABLE = \"\\xff\"\nx.load(rows)")
  end

  # A private method of the app's objects runs where a library calls it on
  # its own self, which such an object may be, or by a send that asks for no
  # public one.
  def test_a_private_method_of_an_object
    { "module Kit; def go = load(rows, :last); end" => [[nil, "last"]], "class Case; def go = self.load(rows); end" => [[nil]], "x.send(:load, rows)" => [[nil]], "x.instance_exec { load(rows) }" => [[nil]], "x.method(:load)" => [nil],
      "module Kit; def go = send(name, rows); NAMES = %i[load]; end" => [[nil]], "x.instance_eval(\"load(1)\")" => [nil], "x.to_enum(:load)" => [nil], "x.instance_method(:load)" => [nil],
      "class Page; class_eval { alias_method :go, :load }; end" => [nil] }.each { |text, found| assert_equal found, passed(text, ["#"]), text }
    ["x.load(rows, :last)", "Page.load(rows)", "x.public_send(:load, rows)", "x.try(:load, rows)", "rows.map(&:load)", "x.public_send(NAMES[y], rows)", "x.public_method(:load)", "x.public_send(Kit.pick, rows)", "rows.each(&Kit.pick)", ":load.to_proc"].each { assert_empty passed(_1, ["#"]), _1 }
    # A class method of the name keeps the wider reading.
    assert_equal [[nil, "last"]], passed("x.load(rows, :last)", ["#", "Page"])
  end

  # The name of a send may be a value for a while, and an eval's too.
  def test_a_send_that_the_text_holds_as_a_value
    ["op = :public_send\ngo(op, :load)", "OPS = %i[send try]\ngo(OPS.first, [:load, rows])", "go(\"public_\#{x}\", :load)", "op = :method\ngo(op).call(:load, rows)",
     "m = x.method(op)\nm.call(:load, rows)", "op = :class_eval\nx.send(op, \"load(1, 2)\")", "op = :\"public_\\x73end\"\ngo(op, :load)"].each { assert_equal [nil], passed(_1), _1 }
    assert_includes passed("op = :public_send\nx.send(op, :load, rows)"), nil
    assert_equal [[]], passed("op = :eval\ngo(op, 'load')")
    ["op = :public_send\nx.send(op, name, rows)", "op = :method\ngo(op, :load)", "op = :eval\ngo(op, :load)", "go(\"_\#{x}\", :load)", "go(\"\#{x}\", :load)", "send(:public_send, :size)\ngo(:load)"].each { assert_empty passed(_1), _1 }
  end

  # A fold with a first value and a name takes the last one as the name.
  def test_the_first_value_of_a_fold_is_no_name
    assert_empty passed("NAMES = %i[load]\nrows.reduce(Kit.pick, :|)")
    assert_equal [[], [nil]], passed("rows.reduce(rows, Kit.pick)")
    assert_equal [[], [nil]], passed("rows.reduce(Kit.pick)")
    # A hash may fill itself with names whose text stands there.
    fill = "module Kit\n  VIA = Hash.new { |all, type| all[type] = :\"on_\#{type}\" }\n  def self.go(x) = x.send(VIA[x.type], x)\nend\n"
    assert_empty passed(fill)
    { "on_" => "lo", ":\"on_\#{type}\"" => "Kit.pick(type)", "|all, type| all" => "|all, type| Kit.go(all); all" }.each { |from, to| assert_equal [[nil]], passed(fill.sub(from) { to }), to }
    # A class may have an `inject` of its own.
    own = "class Kit\n  def self.go(rows)\n    kit = new(rows)\n    kit.inject(Kit.pick, Kit.other)\n  end\n\n  def inject(one, two) = one\nend\n"
    assert_empty passed(own)
    [["kit = new(rows)", "kit = rows"], ["def inject", "def fold"], ["    kit.inject", "    kit = rows\n    kit.inject"], ["def self.go", "def go"]].each { |from, to| assert_equal [[], [nil]], passed(own.sub(from, to)), to }
  end

  def test_a_module_with_an_inject_of_its_own
    kit = "module Kit\n  module Logger\n    class << self\n      def inject(items) = items\n    end\n  end\nend\n"
    call = "def go = Kit::Logger.inject(Kit.pick)\n"
    read = ->(*texts) { Sigfactory::LibraryCalls.in(call, { "load" => ["Page"] }, Set["Object"], *[Sigfactory::LibraryCalls::SENDS, Sigfactory::LibraryValues.none(["load"])], [//], {}, Sigfactory::LibraryCalls.injectors([call, *texts])).fetch("load", []) }
    assert_empty read.(kit)
    assert_empty read.("class Kit::Logger\n  def self.inject(items) = items\nend\n")
    assert_equal [[], [nil]], read.(), "no module of the name"
    assert_equal [[], [nil]], read.(kit.sub("class << self", "class Other")), "a method of its objects"
    assert_equal [[], [nil]], read.(kit.sub("def inject", "def reduce"))
    assert_equal [[], [nil]], read.(kit, "module Box\n  module Kit\n    class Logger < Array\n    end\n  end\nend\n"), "another module that the path may name"
    assert_equal [[], [nil]], read.(kit, "Kit::Logger = rows\n"), "a constant with a value"
  end

  # The name of the method may be a value for a while too: each name that
  # the text writes counts as the one, with what the send passes.
  def test_a_name_that_the_text_holds_as_a_value
    { "name = :load\nx.class.public_send(name, rows, :last)" => [[nil, "last"]], "NAMES = %w[load]\nNAMES.each { |name| x.send(name) }" => [[]], "def go(x, name: :load) = x.send(name, *all)" => [nil],
      "@name = \"load\".to_sym\nx.send(\"\#{@name}\", rows)" => [[nil]], "m = x.method(name)\ngo(:load)" => [nil], "name = :load\nrows.map(&name)" => [nil], "name = :load\nname.to_proc.call(x)" => [nil], ":load.to_proc.call(x)" => [nil],
      "name = :load\n[x, rows].inject(name)" => [[], [nil]], "NAME = :load\nrows.each(&NAME)" => [nil], "def_delegators :@page, *NAMES\nNAMES = [:load]" => [nil], "name = :load\non { send(name, rows) }" => [[nil]], "name = \"lo\#{y}\"\nx.send(name, rows)" => [[nil]], "name = :\"\#{y}ad\"\nx.send(name, rows)" => [[nil]] }.each { |text, found| assert_equal found, passed(text), text }
    ["x.respond_to?(:load)\nx.send(name, *all)", "module Store; alias read load; end\nx.send(name, *all)", "def go(&block) = rows.each(&block)\ngo(:load)", "rows.each(&NAME)\ngo(:load)", "def go = to_enum(__method__)\ngo(:load)", "send(name, *all)\ngo(:load)".then { "module Store; def on = (#{_1.sub("\n", "; ")}); end" },
     "x.send(\"\#{y}=\", rows)\ngo(:load)", "send type: 1\ngo(:load)", "rows.each(&->(row) { row })\ngo(:load)"].each { assert_empty passed(_1), _1 }
  end

  # What a constant, a block's local, or `__method__` holds is a value too.
  def test_a_name_that_a_constant_or_a_block_holds
    ["Owner::NAME = :load", "NAME, X = :load, 1", "NAME ||= :load", "self::NAME = :load", "const_set(:NAME, :load)", "const_set(\"NA\" \"ME\", :load)", "const_set(\"N\#{x}\", :load)", "send(:const_set, :NAME, :load)", "op = :\"const_\#{x}\"\ngo(op, :NAME, :load)",
     "alias put const_set\nput(:NAME, :load)"].each { assert_equal [[nil, "last"]], passed("#{_1}\nx.send(NAME, rows, :last)"), _1 }
    assert_empty passed("go(:load)\nx.send(NAME, rows, :last)")
    ["def go(&block)\n  block = :load\n  rows.each(&block)\nend", "def go(&block)\n  block ||= :load\n  rows.each(&block)\nend", "def go(&block)\n  block, x = :load, 1\n  rows.each(&block)\nend", "def go(&block) = binding.local_variable_set(:block, :load).then { rows.each(&block) }",
     "proc = :load\nrows.each(&proc)", "def proc = :load\nrows.each(&proc())", "def load(row) = x.public_send(__method__, row)"].each { assert_equal [nil], passed(_1), _1 }
    ["def go(&block) = rows.each(&block)\ngo(:load)", "def go(name) = define_method(name) { |*all, &block| x.each(*all, &block) }\ngo(:load)", "def go(&block)\n  frame.binding\n  rows.each(&block)\nend\ngo(:load)", "def load(row) = go(row)\ndef size = x.public_send(__method__)"].each { assert_empty passed(_1), _1 }
  end

  # An escape in a literal gives a character of the name.
  def test_the_ways_a_text_writes_a_name
    ['"lo\x61d"', ':"l\157ad"', '"\u006coad"', '"\u{6c}oad"', '"\u{6C}\x6Fad"', '"\u{6c 6F 61 64}"', '"l\u{ 6f 61 }d"', '"\load"', '"lo" "ad"', "\"lo\" \\\n \"ad\"", "\"lo\\\nad\""].each { assert_equal [[nil, nil]], passed("x.send(#{_1}, rows, side)"), _1 }
    ['"lo\x62d"', '"lo", "ad"', '"\u{6d}oad"'].each { assert_empty passed("x.send(#{_1}, rows, side)"), _1 }
  end

  # A gem may call a send by a name that another gem gives it.
  def test_a_second_name_for_a_send
    assert_equal %i[hand made pass run send_action], Sigfactory::LibraryCalls.renames(["alias pass run\nalias send_action send\nalias_method :hand, :public_send", "alias_method(\"run\", \"__send__\")\nalias sent sender\nalias_method :send, :old_send\ndefine_method(:made, instance_method(:try))\ndefine_method(:other, instance_method(:size))"]).sort
    assert_equal [[nil, "last"]], Sigfactory::LibraryCalls.in("x.hand(:load, rows, :last)", { "load" => ["Page"] }, Set["Object"], %i[send hand]).fetch("load")
  end

  # The caller of such a def writes the arguments, and that call is read.
  def test_a_def_of_the_name_that_hands_on_what_it_takes
    ["def load(*all) = x.load(*all)", "def load(*) = x.load(*)", "def load(...) = x.load(...)", "def load(row, *all, **named) = x.load(row, *all, **named)"].each { assert_empty passed(_1), _1 }
  end

  # Self is the library's own, but in a block, on an object that only the run
  # knows, and in a class whose methods every class answers.
  def test_a_call_on_self_and_on_a_constant
    ["module Store; def go = load(1); end", "module Store; def self.go = load(1); end", "module Store; class << self; def go = load(1); end; end", "module Store; def self.go(name) = define_singleton_method(name) { load(1) }; end", "Store.load(1)", "download(1)", "x.loads(1)", "x.load = 1"].each { assert_empty passed(_1), _1 }
    ["load(1)", "class Object; def go = load(1); end", "module Store; def go = on { load(1) }; end", "module Store; def go(name) = x.define_singleton_method(name) { load(1) }; end", "on { define_method(name) { load(1) } }", "module Store; def x.go = load(1); end", "module Store; class << x; def go = load(1); end; end", "Page.load(1)", "App::Page.load(1)"].each { assert_equal [[nil]], passed(_1), _1 }
  end

  def test_the_files_a_text_runs
    assert_equal [[:require, "a"], [:require_relative, "b"], [:autoload, "c"], [:load, "d.rb"]], Sigfactory::LibraryCalls.requires("require 'a'; require_relative 'b'; autoload :C, 'c'; load 'd.rb'; require name")
    assert_empty Sigfactory::LibraryCalls.requires("x = 1")
  end

  # A constant, a global, or a class variable may take the name in one file
  # and give it to a send in another.
  def test_a_name_that_another_file_holds
    ["NAME = :load", "module Owner; NAME = %w[size load].freeze; end", "Owner::NAME = { a: [:load] }", "NAME, OTHER = :load, 1", "OTHER, (*NAME) = 1, [:load]", "NAME = []\nNAME << :load", "name = :load\nNAME = name", "%w[load].each { |name| NAME = name }", "%w[load].each { NAME = _1 }", "%w[load].each { NAME = it }",
     "for name in [:load] do NAME = name end", "const_set(:NAME, :load)", "x.send(:const_set, \"NAME\", :load)", "alias put const_set\nput(:NAME, :load)", "alias_method :put, :const_set\nput(:NAME, :load)", "op = :const_set\nx.send(op, :NAME, :load)", "const_set(\"N\#{x}\", :load)", "NAME ||= x || :load", "NAME = \"lo\#{x}\"", "NAME = pick(:load)", "FIRST = :load\nNAME = [FIRST]"].each do |text|
      assert_equal [[nil, "last"]], between(text, "x.send(Owner::NAME, rows, :last)"), text
    end
    assert_equal [[nil, "last"]], between("NAMES = [:load]", "NAME = Owner::NAMES.first", "x.send(NAME, rows, :last)")
    { "$name = :load" => "x.send($name, rows)", "@@name = :load" => "x.send(@@name, rows)", "class_variable_set(:@@name, :load)" => "x.send(@@name, rows)" }.each { |text, call| assert_equal [[nil]], between(text, call), text }
    ["name = Owner::NAME\nx.send(name, rows)", "Owner::NAME.each { |name, y| x.send(name, rows) }", "@name = NAME.to_sym\nx.send(@name, rows)", "def go(name = NAME) = x.send(name, rows)", "x.send(y ? NAME : :size, rows)"].each { assert_equal [[nil]], between("NAME = :load", _1).then { |all| all.map { |one| one && [nil] }.uniq }, _1 }
    ["rows.each(&NAME)", "x.send(*NAME, rows)", "x.method(NAME)", "NAME.to_proc.call(x)", "def_delegators :@page, *NAME"].each { assert_equal [nil], between("NAME = :load", _1), _1 }
  end

  # A pattern takes the name out of what holds it, and an alias of a global
  # holds the same value.
  def test_a_name_that_a_pattern_takes_out
    ["NAMES => [name]\nx.send(name, rows)", "NAMES in [name, *]\nx.send(name, rows)", "case NAMES\nin [name] then x.send(name, rows)\nend"].each { assert_equal [[nil]], between("NAMES = [:load]", _1), _1 }
    assert_equal [[nil]], between("VIA = { name: :load }", "VIA => { name: }\nx.send(name, rows)")
    assert_equal [[nil]], between("$name = :load\nalias $other $name", "x.send($other, rows)")
    assert_empty between("NAMES = [:load]", "OTHER => [name]\nx.send(name, rows)")
  end

  def test_a_name_that_no_other_file_holds
    ["NAME = :size", "NAME = ->(row) { row.send(:load) }", "OTHER = :load", "x.send(op, :NAME, :load)", "go(:NAME, :load)", "const_set(:OTHER, :load)", "def go = :load\nNAME = go"].each { assert_empty between(_1, "x.send(NAME, rows, :last)"), _1 }
    assert_empty between("NAME = :load", "x.send(name, rows)\ngo(NAME)")
  end

  # What a method of a module answers is read nowhere, so it may be any name.
  def test_a_name_that_a_module_answers
    assert_equal [[nil, "last"]], passed("x.send(Owner.pick, rows, :last)")
    assert_equal [nil], passed("Owner::Names.pick.to_proc.call(x)")
    ["VIA[:rows].call", "$via.fetch(:rows)", "@@via[0].name", "Owner.config.name", "const_get(:NAME)", "Owner.const_get(name).first", "self.class.class_variable_get(:@@name)"].each { assert_equal [[nil, "last"]], passed("x.send(#{_1}, rows, :last)"), _1 }
    ["name", "pick", "row.name", "@via.name", "self.name"].each { assert_empty passed("x.send(#{_1}, rows, :last)"), _1 }
    ["Store.send(Owner.pick, rows)", "Shellwords.method(:split).to_proc"].each { assert_empty passed(_1), _1 }
  end

  # A list or a hash of a constant is read as written out where each name in
  # it stands in the text.
  def test_a_table_of_names_that_a_text_computes
    kinds = ->(*texts) { Sigfactory::LibraryCalls.tables(["x.send(VIA[:rows], rows)", *texts]) }
    ["{ rows: :size }", "{ rows: :size }.freeze", "%w[size count].freeze", "{}", "{ rows: ->(x) { x.size }, all: [:a, nil] }", "Hash.new { |all, type| all[type] = :\"on_\#{type}\" }"].each { assert_equal({ VIA: true }, kinds.("VIA = #{_1}"), _1) }
    ["{ rows: %w[lo ad].join.to_sym }", "[pick]", "{ rows: OTHER }", "{ rows: \"lo\#{x}\" }", "{ **more }", "[*more]", "Kit.new", "{}.each_with_object({}) { |x, all| all[x] = 1 }"].each { assert_empty kinds.("VIA = #{_1}"), _1 }
    ["VIA[:rows] = :size", "VIA.fetch(:rows)", "VIA << 'size'", "instance_methods(false).each { |m| VIA[m.name.to_sym] = m }", "Other::VIA.key?(:x)"].each { assert_equal({ VIA: true }, kinds.("VIA = {}", _1), _1) }
    ["VIA[:rows] = pick", "Kit::VIA[:rows] = x + y", "VIA[:rows] ||= pick", "VIA.merge!(more)", "VIA.store(:rows, name)", "VIA.default_proc = pick", "def add(name) = VIA[:rows] = name", "VIA.push { pick }", "VIA[:rows], x = pick",
     "instance_methods(false).each { |m| m = pick; VIA[m] = m }", "kit.instance_methods(false).each { |m| VIA[m] = m }", "names.each { |m| VIA[m] = m }"].each { assert_equal({ VIA: false }, kinds.("VIA = {}", _1), _1) }
    # Another name for the table is a way to put a name in, unless it is frozen.
    ["OTHER = VIA\nOTHER[:rows] = pick", "def self.options = VIA", "@all = Kit::VIA", "fill(VIA)"].each do |text|
      assert_equal({ VIA: false }, kinds.("VIA = { rows: :size }", text), text)
      assert_equal({ VIA: true }, kinds.("VIA = { rows: :size }.freeze", text), text)
    end
    own = "class Kit\n  VIA = { rows: :size }\n  def go(x) = x.send(VIA[:rows], rows)\nend\n"
    [[{}, []], [{ VIA: true }, []], [{ VIA: false }, [[nil]]]].each do |tables, found|
      assert_equal found, Sigfactory::LibraryCalls.in(own, { "load" => ["Page"] }, Set["Object"], Sigfactory::LibraryCalls::SENDS, Sigfactory::LibraryValues.none(["load"]), [//], tables).fetch("load", [])
    end
  end

  # The default of a fetch is a value of the caller's.
  def test_a_fetch_from_a_table_with_a_default
    found = lambda do |call|
      Sigfactory::LibraryCalls.in("x.send(#{call}, rows)", { "load" => ["Page"] }, Set["Object"], Sigfactory::LibraryCalls::SENDS, Sigfactory::LibraryValues.none(["load"]), [//], { VIA: true }).fetch("load", [])
    end
    ["VIA.fetch(:rows)", "VIA.fetch(:rows, :size)"].each { assert_empty found.(_1), _1 }
    ["VIA.fetch(:rows, Owner.pick)", "VIA.fetch(:rows, pick)"].each { assert_equal [[nil]], found.(_1), _1 }
  end

  # However the call is laid out, and whatever hands the answer on to it.
  def test_a_name_that_a_module_answers_behind_something_else
    ["\n  Owner.pick", "\tOwner.pick", "(Owner.pick)", "nil || Owner.pick", "y ? Owner.pick : :size", "\"\#{Owner.pick}\"", "Owner::pick"].each { assert_equal [[nil, "last"]], passed("x.send(#{_1}, rows, :last)"), _1 }
    ["x.send(*Owner.all)", "Owner.all.first.to_proc.call(x)"].each { assert_equal [nil], passed(_1), _1 }
    assert_equal [[], [nil]], passed("[x, rows].inject(Owner.pick)")
    ["rows.each(&-> { Owner.pick })", "rows.each(&Owner.pick)"].each { assert_empty passed(_1), _1 }
  end

  def test_an_alias_of_a_global_holds_what_either_name_is_given
    assert_equal [[nil]], between("alias $other $name", "$other = :load", "x.send($name, rows)")
  end

  # @rbs *texts: String
  def between(*texts)
    names = { "load" => ["Page"] }
    Sigfactory::LibraryCalls.in(texts.last, names, Set["Object"], Sigfactory::LibraryCalls::SENDS, Sigfactory::LibraryValues.of(texts, names.keys)).fetch("load", [])
  end

  def test_the_files_a_text_runs_from_its_own_folder
    ["require File.expand_path(\"../b\", __dir__)", "load File.join(__dir__, \"..\", \"b\")", "require \"\#{__dir__}/../b\"", "require_relative \"../b\""].each { assert_equal [[:require_relative, "../b"]], Sigfactory::LibraryCalls.requires(_1), _1 }
    ["require File.join(root, \"b\")", "require File.expand_path(name, __dir__)", "require \"\#{root}/b\""].each { assert_empty Sigfactory::LibraryCalls.requires(_1), _1 }
  end

  # A file outside the bundle counts where the app requires it, and where
  # such a file requires the next, loaded or not. The app's own calls are
  # GivenNames' to read. No lock pins such a file, so it is an input.
  def test_the_files_outside_the_bundle
    Dir.mktmpdir do |outside|
      Dir.mktmpdir do |root|
        outside, root = [outside, root].map { File.realpath(_1) }
        Probe.write(outside, "entry.rb", "def go\n  require_relative \"late\"\n  require_relative \"nested[1]\"\nend\n")
        Probe.write(outside, "late.rb", "def went(box) = box.class.pick_a_side(box, :left)\n")
        Probe.write(outside, "nested[1].rb", "def goes(box) = box.class.send(:public_send, :pick_a_side, box, :nested)\n")
        Probe.write(outside, "other.rb", "def gone(box) = box.class.pick_a_side(box, :right)\n")
        Probe.write(root, "tools/box.rb", "require #{File.join(outside, "entry").inspect}\nrequire \"json\"\nBox.pick_a_side(1, :own)\n")
        required = Sigfactory::Workspace.new(root).outside_requires
        entry = "../#{File.basename(outside)}/entry.rb"
        assert_equal [entry], required

        files = Sigfactory::Reflect.outside(root, required, Sigfactory::Reflect.bundled(root))
        assert_equal %w[entry.rb late.rb nested[1].rb].map { File.join(outside, _1) }, files.select { _1.start_with?(outside) }.sort
        assert_equal({ "Box.pick_a_side" => [[nil, "left"], [nil, "nested"]] }, Sigfactory::Reflect.library_calls(["Box.pick_a_side"], files))

        read = Sigfactory::Inputs.read(root, ["tools/*.rb"]).and(root, Sigfactory::Reflect.unpinned(root, required, files))
        assert_equal %w[entry.rb late.rb nested[1].rb], read.files.keys.grep(/#{File.basename(outside)}/).map { File.basename(_1) }.sort
        assert read.autoloaded?("tools/box.rb")
        Probe.write(outside, "nested[1].rb", "")
        assert_equal [entry.sub("entry", "nested[1]")], read.reread(root).changes_since(read)
      end
    end
  end

  # A gem of a path in the app's own folder is a library's, not the app's.
  def test_a_file_of_a_library_is_not_autoloaded
    Dir.mktmpdir do |root|
      Probe.write(root, "engines/box/lib/box.rb", "")
      read = Sigfactory::Inputs.read(root, ["./engines/box/**/*.rb"])
      assert_equal ["./engines/box/lib/box.rb"], read.files.keys
      refute read.autoloaded?("./engines/box/lib/box.rb")
    end
  end
end
