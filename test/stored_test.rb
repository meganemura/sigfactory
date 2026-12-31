# frozen_string_literal: true

require "test_helper"
require "sigfactory/interfaces"
require "sigfactory/any_value"
require "sigfactory/stored"
require "sigfactory/workspace"

# A parameter that a method keeps in an instance variable is read on through
# the variable: by the rest of the run, by an object that the run makes, and
# by the other methods of the object. Each row is held to Ruby: where an
# interface is written, a call with a value that answers nothing never comes
# back, and where `top` is, no method of the class asks the value for one.
class StoredTest < Minitest::Test
  Stored = Sigfactory::Stored
  Interfaces = Sigfactory::Interfaces
  Outline = Sigfactory::Outline
  Results = Sigfactory::Results

  # What every object answers here.
  EVERYONE = %w[to_s nil? ! == is_a? class inspect hash].freeze

  # Answers what every object does, and nothing else.
  class Blank
    def answers = false
  end

  # The writes of instance variables, as the checker reports them.
  def writes(node, path, nesting = [], within = nil, singleton = false, found = [])
    case node
    when Prism::ClassNode, Prism::ModuleNode
      nesting += [node.constant_path.slice]
      within = nil
    when Prism::DefNode then within, singleton = node.name.to_s, !node.receiver.nil?
    when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
      found << Results::Assignment.new(path:, line: node.location.start_line, owner: "::#{nesting.join("::")}", name: node.name.to_s, type: "untyped", within:, singleton: within.nil? || singleton)
    end
    node.compact_child_nodes.each { writes(_1, path, nesting, within, singleton, found) }
    found
  end

  # The decisions on the parameters of the texts' methods, by "Q#m x".
  # below names each class's superclass in the texts.
  def decide(source, below: {})
    texts = { "q.rb" => source }
    methods = Sigfactory::Needs.new(texts, ->(_, _) { [] }).methods
    outlines = Outline.of(source)
    readers = Outline.attribute_readers(source).to_h { |owner, name, variable| [[owner, name], variable] }
    related = Hash.new { |hash, key| hash[key] = [] }
    below.each { |low, high| related["::#{low}"] << "::#{high}" and related["::#{high}"] << "::#{low}" }
    publics = outlines.to_h { |each| ["::#{each.name}", each.defined_methods.select { !_1.singleton && _1.visibility == "public" && _1.name != "initialize" }.map { |method| "::#{each.name}##{method.name}" }] }
    families = methods.keys.to_h { |key| [key, (owner, name = key.split("#", 2)) && name ? related[owner].map { "#{_1}##{name}" }.select { methods.key?(_1) } : []] }
    targets = lambda do |path, call|
      line = call.location.start_line
      around = methods.values.flatten.find { |each| line.between?(each.node.location.start_line, each.node.location.end_line) && each.node.location.start_offset <= call.location.start_offset && call.location.end_offset <= each.node.location.end_offset }
      made = call.receiver
      owner = around&.key.to_s[/\A(.*)[#.]/, 1]
      reached = if call.name == :new then ["#{made ? "::#{made.slice}" : owner}#initialize"]
                elsif made.nil? || made.is_a?(Prism::SelfNode) then ["#{owner}#{around&.key.to_s.include?("#") ? "#" : "."}#{call.name}"]
                elsif made.is_a?(Prism::CallNode) && made.name == :new then ["#{made.receiver ? "::#{made.receiver.slice}" : owner}##{call.name}"]
                elsif made.is_a?(Prism::ConstantReadNode) then ["::#{made.name}.#{call.name}"]
                else []
                end
      reached.flat_map { [_1, *families[_1]] }.select { methods.key?(_1) || readers.key?(_1.split("#", 2)) }
    end
    stores, written = Stored.marked(methods, writes(Prism.parse(source).value, "q.rb"))
    variables = Results.variables(written, attributes: Outline.attribute_writers(source), related: related.to_h)
    variables = Sigfactory::Workspace.set_writes(variables, Sigfactory::Workspace.variable_sets(texts), related)
    stored = Stored.new(stores, variables, methods, readers, targets, ->(owner) { Set[owner, *related[owner]] unless below["#{owner.delete_prefix("::")}"] == "Library" }, publics: ->(owner) { publics.fetch(owner, []) }, texts:)
    everyone = ->(name) { EVERYONE.include?(name) }
    known = Interfaces::Known.new(open: {}, families:, typed: Set.new, later: Set.new, makes: Set.new, everyone:, null: everyone, falsy: everyone)
    needs = Sigfactory::Needs.new(texts, targets, stored:)
    rows, refused = Interfaces.candidates(needs, known, Sigfactory::AnyValue.new(needs.methods, targets, everyone:, stored:))
    (rows.map(&:decision) + refused).to_h { |each| ["#{each.owner.delete_prefix("::")}#{each.method.start_with?("self.") ? each.method.sub("self", "") : "##{each.method}"} #{each.parameter}", each] }
  end

  # What is written for x of a method: the methods, with `kept` where the
  # object asks, or nil.
  def asked(source, spot, **)
    decision = decide(source, **).fetch(spot)
    # What every object answers stands beside `top`, for a BasicObject.
    return [Interfaces::TOP] if Interfaces.top?(decision)

    decision.asks.empty? ? nil : [*decision.asks, *("kept" if decision.kept)]
  end

  def klass(body) = "class Q\n#{body.gsub(/^/, "  ")}\nend\n"

  # A method that reads the variable and ends the run for the class of what it
  # holds refuses values, as one that gets the value does.
  def test_a_reader_of_the_variable_that_refuses_a_class
    body = "def initialize(x) = (@x = x)\ndef go\n  END\n  1\nend"
    ["raise \"no\" unless @x.is_a?(String)", "raise \"no\" if @x.nil?"].each { |each| assert_nil asked(klass(body.sub("END", each)), "Q#initialize x"), each }
    ["raise \"no\" if rand > 2\n  @x.to_s", "@x.nil? ? 1 : 2"].each { |each| assert_equal [Interfaces::TOP], asked(klass(body.sub("END", each)), "Q#initialize x"), each }
  end

  # One run stores the value and asks it.
  def test_a_run_that_stores_and_asks
    {
      "def m(x)\n  @x = x\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x, @y = x, 1\n  @x.title\nend" => ["title"],
      "attr_reader :x\ndef m(x)\n  @x = x\n  read\nend\ndef read = self.x.title" => ["title"],
      "def m(x)\n  @x = x\n  one\nend\ndef one = two\ndef two = @x.title" => ["title"],
      "def m(x)\n  @x = x if x\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x = x\n  return if @x.nil?\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x = x\n  [1].each { @x.title }\nend" => nil,
      "def m(x)\n  @x = x\n  @x.title if rand > 2\nend" => nil,
      "def m(x)\n  @x.title rescue 1\n  @x = x\nend" => nil,
      "def m(x)\n  @x = x if rand > 2\n  @x.title rescue 1\nend" => nil,
      "def m(x)\n  @x = x\n  read\nend\ndef read\n  @x.title\nrescue NoMethodError\n  1\nend" => nil,
      "def m(x)\n  @x = x\n  read\nend\ndef read = catch(:a) { throw :a; @x.title }" => nil,
      "def m(x)\n  @x = x\n  read { return 1 }\nend\ndef read\n  yield\n  @x.title\nend" => nil,
      "def m(x)\n  other\n  @x = x\n  unless @done\n    @done = true\n  end\n  @x.title\nend\ndef other = 1" => ["title"],
      # Code that runs may store another value ahead of the read.
      "def m(x)\n  @x = x\n  [1].each { break }\n  @x.title\nend" => nil,
      "def m(x)\n  @x = x\n  other\n  @x.title\nend\ndef other = 1" => nil,
      "def m(x)\n  @x = x\n  read\nend\ndef read\n  other\n  @x.title\nend\ndef other = 1" => nil,
      "def m(x)\n  @x = x\n  y = Loaded\n  @x.title\nend" => nil,
      "def m(x)\n  @x = x\n  y = { self => 1 }\n  @x.title\nend" => nil,
      "def m(x)\n  @x = x\n  other\n  y = @x\n  y.title\nend\ndef other = 1" => nil,
      "def m(x)\n  other\n  @x = x\n  y = @x\n  other\n  y.title\nend\ndef other = 1" => ["title"],
      "def m(x)\n  @x = x\n  @x.title\n  @x.name\nend" => ["title"],
      "def m(x)\n  @x = x\n  other\n  @x = x\n  @x.title\nend\ndef other = 1" => ["title"]
    }.each do |body, expected|
      expected.nil? ? assert_nil(asked(klass(body), "Q#m x"), body) : assert_equal(expected, asked(klass(body), "Q#m x"), body)
      assert_raises(NoMethodError, body) { build(klass(body)).new.m(Blank.new) } if expected
    end
  end

  # Another method writes the variable too, so a read is one of the
  # parameter only right after the store.
  def test_a_variable_that_other_code_writes_too
    other = "def n = @x = \"\"\n"
    {
      "def m(x)\n  @x = x\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x, @y = x, 1\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x = \"\"\n  @x = x\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x = x if x\n  @x.title\nend" => ["title"],
      "def m(x)\n  @x = x\n  read\nend\ndef read = @x.title" => ["title"],
      "attr_reader :x\ndef m(x)\n  @x = x\n  read\nend\ndef read = self.x.title" => ["title"],
      "def initialize(y = nil) = @y = y\ndef m(x)\n  @x = x\n  [1, @x.title].each { @x.name }\nend" => ["title"],
      "def m(x)\n  @x = x\n  other\n  @x.upcase\nend\ndef other = 1" => nil,
      "def m(x)\n  @x = x\n  n\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  read\nend\ndef read\n  @x = \"\"\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  @x = \"\"\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  @x, @y = \"\", 1\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  @x ||= \"\"\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  @x &&= \"\"\n  @x&.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  @x = \"\" if x\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  for @x in [\"\"] do end\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  begin\n    raise \"\"\n  rescue => @x\n    @x.message\n  end\nend" => nil,
      "def m(x)\n  @x = x\n  while @x.itself.nil?\n    @x = \"\"\n  end\n  @x.upcase rescue 1\nend" => nil,
      "def m(x)\n  @x = x\n  y = (@x = \"\")\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = \"\"\n  [1].each { @x = x }\n  @x.upcase rescue 1\nend" => nil,
      "def m(x)\n  @x = \"\"\n  Object.new.instance_eval { @x = x }\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  tap { @x = \"\" }\n  @x.upcase\nend" => nil,
      "def m(x)\n  @x = x\n  Object.new.instance_eval { @x.to_a }\nend" => nil,
      "def m(x)\n  @x = x\nend\ndef read = @x.title" => nil
    }.each do |body, expected|
      expected.nil? ? assert_nil(asked(klass(other + body), "Q#m x"), body) : assert_equal(expected, asked(klass(other + body), "Q#m x"), body)
      next if expected.nil?

      assert_raises(NoMethodError, body) { build(klass(other + body)).new.m(Blank.new) }
    end
    # What an initialize keeps so is no part of what its object asks.
    assert_nil asked("class Q\n  def initialize(x) = @x = x\n  def n = @x = \"\"\n  def read = @x.title\nend\n", "Q#initialize x")
    assert_equal ["title"], asked("class Q\n  def initialize(x)\n    @x = x\n    @x.title\n  end\n  def n = @x = \"\"\nend\n", "Q#initialize x")
  end

  # Something else may stand in the variable when it is read.
  def test_a_variable_that_may_hold_another_value
    [
      "def m(x)\n  @x = x\n  @x = \"\"\n  @x.upcase\nend",
      "def n = @x = \"\"\ndef m(x)\n  @x = x\n  n\n  @x.upcase\nend",
      "attr_writer :x\ndef m(x)\n  @x = x\n  self.x = \"\"\n  @x.upcase\nend",
      "def m(x)\n  @x = x\n  instance_variable_set(:@x, \"\")\n  @x.upcase\nend",
      "def m(x)\n  @x = x\n  @x ||= \"\"\n  @x.upcase\nend",
      # The method runs again on the same object before the read.
      "def m(x, again = true)\n  @x = x\n  m(\"\", false) if again.itself\n  @x.upcase\nend",
      "def m(x, again = true)\n  @x = x\n  n if again.itself\n  @x.upcase\nend\ndef n = o\ndef o = m(\"\", false)",
      "def m(x, again = true)\n  @x = x\n  send(:m, \"\", false) if again.itself\n  @x.upcase\nend",
      "def m(x, again = true)\n  @x = x\n  R.turn(self) if again.itself\n  @x.upcase\nend",
      "def m(x, &block)\n  @x = x\n  block&.call\n  @x.upcase\nend",
      "def m(x)\n  @x = x\n  yield if block_given?\n  @x.upcase\nend",
      "def m(x)\n  @x = x\n  @hook&.call\n  @x.upcase\nend"
    ].each { |body| assert_nil asked(klass(body), "Q#m x"), body }
    assert_nil asked("class Q\n  def m(x)\n    @x = x\n    n\n    @x.upcase\n  end\n  def n = nil\nend\nclass P < Q\n  def n = @x = \"\"\nend\n", "Q#m x", below: { "P" => "Q" })
  end

  def test_an_inherited_call_can_replace_the_stored_argument
    source = <<~RUBY
      class Q < Library
        def save(x)
          @x = x
          refresh
          @x.title
        end
        def read = @x.title
      end
    RUBY
    # Only the subclass is visible to the analysis.
    assert_nil asked(source, "Q#save x", below: { "Q" => "Library" })

    library = <<~RUBY
      class Library
        Book = Struct.new(:title)
        def refresh = @x = Book.new("new")
      end
    RUBY
    object = build(library + source).new
    assert_equal "new", object.save(Object.new)
    assert_equal "new", object.read
  end

  # The method runs again by a way that names it in no plain call, or that a
  # library goes.
  def test_a_method_that_runs_again_by_another_way
    again = "def m(x)\n  @x = x\n  if @done.nil?\n    @done = 1\n    GO\n  end\n  @x.upcase\nend\n"
    {
      "again(\"\")" => ["alias again m", "alias_method :again, :m", "define_method(:again) { |y| m(y) }", "class_eval \"def again(y) = m(y)\"", "def method_missing(_, y) = m(y)"],
      "\"\#{itself}\"" => ["def to_s = m(\"\")"],
      "[*itself]" => ["def to_a = [m(\"\")]"],
      "(case 1 when itself then 1 end)" => ["def ===(_) = m(\"\")"],
      "(KEPT << itself) && HOOK.call" => ["KEPT = []\nHOOK = -> { KEPT.last.m(\"\") }"]
    }.each do |go, all|
      all.each do |more|
        source = klass(again.sub("GO", go) + more)
        assert_nil asked(source, "Q#m x"), source
        assert_equal "", build(source).new.m(Blank.new), source
      end
    end
    library = "def assign(all) = all.each { |name, value| public_send(\"#{name}=\", value) }\ndef done=(_)\n  m(\"\")\nend\n"
    assert_nil asked(klass(again.sub("GO", "assign(done: true)")) + klass(library), "Q#m x")
  end

  # Another body answers the reader's name on some object of the class.
  def test_a_reader_that_another_body_answers
    read = "class Q\n  attr_reader :x\n  def m(x)\n    @x = x\n    self.x.title\n  end\nend\n"
    assert_equal ["title"], asked(read, "Q#m x")
    assert_nil asked("#{read}class P < Q\n  def x = \"\"\nend\n", "Q#m x", below: { "P" => "Q" })
    assert_nil asked("#{read}class R\n  def go(all)\n    def all.x = \"\"\n  end\nend\n", "Q#m x")
    assert_nil asked("#{read}module R\n  def x = \"\"\nend\n", "Q#m x")
  end

  # Something else than the methods of the class reads the variable.
  def test_a_variable_that_is_read_elsewhere
    kept = "class Q\n  attr_reader :x\n  def initialize(x) = @x = x\n  def read = @x.nil?\nend\n"
    assert_equal [Interfaces::TOP], asked("#{kept}class R\n  def read = @x.title\nend\n", "Q#initialize x")
    [
      "class R\n  def go = Class.new(Q) { def cry = @x.title }\nend", "class R\n  def go = Class.new(Q) { def cry = x.title }\nend",
      "class R\n  def go = Q.class_eval { def cry = @x.title }\nend", "ready { Q.class_eval { def cry = @x.title } }",
      "module R\n  def cry = @x.title\nend", "class R\n  def go(all)\n    def all.cry = @x.title\n  end\nend",
      "class R\n  def go = Q.class_eval(\"def cry = @x.title\")\nend", "class Q\n  def_delegators TO, :title\nend", "TO = :@x"
    ].each { |more| refute_equal [Interfaces::TOP], asked("#{kept}#{more}\n", "Q#initialize x"), more }
  end

  # A class below takes the one public method that asks away.
  def test_a_public_method_that_a_class_below_hides
    kept = "class Q\n  def initialize(x) = @x = x\n  def one = @x.title\nend\n"
    assert_equal %w[title kept], asked("#{kept}class P < Q\nend\n", "Q#initialize x", below: { "P" => "Q" })
    ["private def one = @x.title", "private :one", "undef one", "undef_method :one"].each do |more|
      assert_nil asked("#{kept}class P < Q\n  #{more}\nend\n", "Q#initialize x", below: { "P" => "Q" }), more
    end
  end

  # An object that the run makes keeps the value and is asked at once.
  def test_an_object_made_for_one_call
    made = "class R\n  def initialize(x) = @x = x\n  def call = @x.title\n  def maybe = rand > 2 ? @x.title : 1\nend\n"
    assert_equal ["title"], asked("#{made}#{klass("def m(x) = R.new(x).call")}", "Q#m x")
    assert_equal ["title"], asked("class Q\n  def initialize(x) = @x = x\n  def self.m(x) = new(x).call\n  def call = @x.title\nend\n", "Q.m x")
    assert_nil asked("#{made}#{klass("def m(x) = R.new(x).maybe")}", "Q#m x")
    assert_nil asked("#{made}#{klass("def m(x) = R.new(x)")}", "Q#m x")
    assert_nil asked("#{made}#{klass("def m(x) = R.new(x).dup.call")}", "Q#m x")
    assert_nil asked("#{made.sub("= @x = x", "\n    return if rand > 2\n    @x = x\n  end")}#{klass("def m(x) = R.new(x).call")}", "Q#m x")
  end

  # No method of the class asks the variable for anything.
  def test_a_variable_that_takes_any_value
    base = "def initialize(x) = @x = x\n"
    ["def read = \"\#{@x}\"", "attr_reader :x\nprivate :x\ndef read = x.nil?", "def read = @x.nil? ? 1 : 2", "def read = [1, 2].size"].each do |body|
      assert_equal [Interfaces::TOP], asked(klass(base + body), "Q#initialize x"), body
      build(klass(base + body)).new(Blank.new).read
    end
    ["def read = @x", "def read\n  return @x\nend", "def read = keep(@x)\ndef keep(y) = y.title", "def read = instance_variable_get(:@x).title", "def read = [@x].first",
     "attr_reader :x\ndelegate :title, to: :x", "def read = \"\#@x\"", "define_method(:read) { @x.title }", "def read = other { @x.title }", "def read = instance_variables"].each do |body|
      refute_equal [Interfaces::TOP], asked(klass(base + body), "Q#initialize x"), body
    end
    refute_equal [Interfaces::TOP], asked("class Q < Library\n  def initialize(x) = @x = x\nend\n", "Q#initialize x", below: { "Q" => "Library" })
    # A class below, or a method that hands its own parameter to a class with
    # a public reader, may ask for more.
    refute_equal [Interfaces::TOP], asked("#{klass(base)}class P < Q\n  def read = @x.title\nend\n", "Q#initialize x", below: { "P" => "Q" })
    shown = klass("attr_reader :x\n#{base}def self.m(x) = new(x).x.title")
    assert_equal [Interfaces::TOP], asked(shown, "Q#initialize x")
    refute_equal [Interfaces::TOP], asked(shown, "Q.m x")
    refute_equal [Interfaces::TOP], asked(klass("attr_reader :x\nprotected :x\ndef m(x)\n  @x = x\n  tap { |o| o.x.title }\nend"), "Q#m x")
  end

  # A write gives the value on, and so does every part of a body whose value
  # goes on.
  def test_a_write_gives_the_value_on
    ["y = @x = x\ny.title", "(@x = x).title", "y = (@x, @z = x, 1)\ny.first.title", "z = y = x\nz.title", "y = case 1 when 1 then x end\ny.title", "y = begin\n  raise\nrescue\n  x\nend\ny.title", "z = (y ||= x)\nz.title"].each do |body|
      source = klass("def m(x)\n#{body}\nend")
      refute_equal [Interfaces::TOP], asked(source, "Q#m x"), body
      assert_raises(NoMethodError, body) { build(source).new.m(Blank.new) }
    end
    assert_equal [Interfaces::TOP], asked(klass("def m(x)\n  y = \"\#{x}\"\n  @x = x\n  y.size\nend"), "Q#m x")
  end

  # What some method calls on the variable, and every object answers, stands
  # beside `top`, also for a method that hands its parameter to `new`.
  def test_what_every_object_answers
    source = klass("def initialize(x) = @x = x\ndef self.m(x) = new(x).read\ndef read = \"\#{@x}\"\ndef other = @x.nil?")
    found = decide(source)
    assert_equal [Interfaces::TOP, "nil?", "to_s"], found.fetch("Q#initialize x").asks
    assert_equal [Interfaces::TOP, "nil?", "to_s"], found.fetch("Q.m x").asks
    assert_equal [Interfaces::TOP], decide(klass("def initialize(x) = @x = x")).fetch("Q#initialize x").asks
  end

  # The object asks, and no run of initialize does.
  def test_what_the_object_asks
    base = "def initialize(x) = @x = x\n"
    {
      "def one = @x.title" => %w[title kept],
      "def one = @x.title\ndef two = @x.name" => %w[name title kept],
      "def one = two\nprivate\ndef two = @x.title" => %w[title kept],
      "def one = @x.title if true\nprivate\ndef two = @x.name" => nil,
      "def one = rand > 2 ? @x.title : 1\ndef two = @x.name" => %w[name kept],
      "def one = raise(NotImplementedError)" => [Interfaces::TOP],
      "private\ndef two = @x.title" => nil,
      "protected\ndef two = @x.title" => nil
    }.each do |body, expected|
      expected.nil? ? assert_nil(asked(klass(base + body), "Q#initialize x"), body) : assert_equal(expected, asked(klass(base + body), "Q#initialize x"), body)
    end
    # The run of initialize asks: the stronger statement stands alone.
    assert_equal %w[title], asked(klass("def initialize(x)\n  @x = x\n  @x.title\nend\ndef one = @x.name"), "Q#initialize x")
    # A class below answers the method without the value.
    assert_nil asked("#{klass("#{base}def one = @x.title")}class P < Q\n  def one = 1\nend\n", "Q#initialize x", below: { "P" => "Q" })
  end

  def test_nil_where_no_method_of_the_object_asks_nil_for_anything
    source = klass("def initialize(x) = @x = x\ndef one = @x&.title\ndef two\n  return if @x.nil?\n  @x.name\nend")
    assert_equal %w[nil], decide(source).fetch("Q#initialize x").passes
    assert_empty decide(source.sub("@x&.title", "@x.title")).fetch("Q#initialize x").passes
  end

  # The class of the source, apart from every other.
  def build(source) = Module.new.tap { _1.module_eval(source) }.const_get(:Q)
end
