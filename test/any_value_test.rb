# frozen_string_literal: true

require "test_helper"
require "sigfactory/any_value"
require "sigfactory/interfaces"

# Which parameters take any value: each read of one is of a form that asks
# nothing an object may lack, in the method itself and in those it hands the
# value to.
class AnyValueTest < Minitest::Test
  EVERYONE = Object.new.public_methods.map(&:to_s) + %w[blank? present? presence try]

  # reached names what a call by a name reaches, as the checker says it.
  def any(source, reached = {})
    texts = { "q.rb" => source }
    targets = ->(_, call) { reached.fetch(call.name, []) }
    needs = Sigfactory::Needs.new(texts, targets)
    Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(name) { EVERYONE.include?(name) })
  end

  def takes?(body, reached = {}) = any("class Q\n  def m(x, y = nil)\n#{body}\n  end\nend\n", reached).takes?("::Q#m", 0)

  FREE = [
    "1", "x", "return x if y\n2", "x.to_s.strip", '"a #{x} b"', "x ? 1 : 2", "!x", "x.nil? || x.is_a?(String)", "[x, 1]", "{ a: x }", "y = x\ny.to_s",
    "x.presence || 1", "x.try(:name)", "x = x.to_s\nx.strip", "[1].each { x.to_s }", "case x\nwhen \"a\", 1 then 2\nend", "while x\n  break\nend", "x == 1",
    "x ||= 3", "begin\n  x.to_s\nrescue ArgumentError\n  x\nend", "defined?(x)", "-> { x.to_s }", "y.name(x.to_s)"
  ].freeze

  ASKS = [
    "x.name", "x&.name", "x.presence.name", "y = x\ny.name", "@x = x", "y.name(x)", "y.name([x])", "y.name(a: x)", "y.name(*x)", "y.name(&x)", "x.try { |v| v.name }",
    "x.then { |v| v.name }", "x.tap { |v| v.name }", "x.send(:name)", "x.class.name", "yield x", "super", "super(x)", "binding", "eval(\"x\")", "case x\nwhen y then 1\nend",
    "case x\nin { a: } then a\nend", "[1].map { x }", "a, b = x", "x += 1", "1..x", "y[x]", "y == x", "return x.name if y\n1", "x = x.name", "[1].each { x = x.to_s }\nx.name",
    "raise x", "if y\n  x = x.to_s\nend\nx.strip", "instance_exec(1) { 2 }", "\"\#{x.name}\"", "x.to_s(&x)", "Q.new(x)", "y.name = x", "y ||= x\ny.name", "[1].each { next x }"
  ].freeze

  # An answer that everyone gives, called with more than everyone takes, or
  # with an argument that not every object is.
  MISFITS = [
    "x.to_s(16)", "x.to_s(:db)", "x.to_s(a: 1)", "x.to_s(*[16])", "x.inspect(1)", "x.nil?(1)", "x.frozen?(1)", "x.hash(1)", "x.itself(1)", "x.freeze(1)", "x.presence(1)", "x.==", "x.==(1, 2)",
    "x.respond_to?", "x.respond_to?(y)", "x.respond_to?(:a, true, 1)", "x.is_a?(\"String\")", "x.is_a?(y)", "x.is_a?(String, 1)", "x.instance_of?(:String)", "x.try", "x.try(y)", "x.try(:upcase, 1)"
  ].freeze

  # What `try` gives is what a method of the value gives, or nil.
  TRIED = ["x.try(:upcase).size", "x.try(:size) + 1", "x.try(:to_a)[0]", "1 + x.try(:size)", "y = x.try(:upcase)\ny.size"].freeze

  # A body that refuses values itself, so that a type could be written there.
  REFUSES = [
    "raise ArgumentError, \"no\" unless x.is_a?(String)\n1", "fail \"no\" if x.nil?\nx.to_s", "case x\nwhen String then 1\nelse raise \"no\"\nend", "x || raise(\"no\")", "throw :no unless x\n1", "exit if x.nil?",
    "Kernel.abort(\"no\") if x.nil?", "[1].each { raise \"no\" if x.nil? }", "refuse unless x\n1", "check(x)\n1",
    "raise \"no\" unless x == :a\n1", "raise \"no\" unless :a == x\n1", "raise \"no\" unless %i[a b].include?(x)\n1", "raise \"no\" unless x.in?(y)\n1", "z = x\nraise \"no\" unless (z)\n1", "raise x", "refuse if x.blank?\n1"
  ].freeze

  def test_an_answer_called_with_what_some_object_does_not_take
    assert_equal [], MISFITS.select { takes?(_1) }
    fits = ["x.respond_to?(:a)", "x.respond_to?(\"a\", true)", "x.is_a?(String)", "x.is_a?(::Array)", "x.eql?(y)", "x.try(\"name\")", "x.try(:name) ? 1 : 2"]
    assert_equal fits, fits.select { takes?(_1) }
  end

  def test_what_try_gives_is_the_values_own
    assert_equal [], TRIED.select { takes?(_1) }
  end

  def test_a_body_that_refuses_a_value_itself
    source = ->(body) { "class Q\n  def m(x, y = nil)\n#{body}\n  end\n  def refuse = deny\n  def deny = raise(\"no\")\n  def check(z) = z || refuse\nend\n" }
    reached = { refuse: ["::Q#refuse"], deny: ["::Q#deny"], check: ["::Q#check"] }
    assert_equal [], REFUSES.select { any(source.call(_1), reached).takes?("::Q#m", 0) }
    assert any(source.call("x.to_s"), reached).takes?("::Q#m", 0)
  end

  # A body that ends for another reason than the class of the value, or for
  # what every object answers, takes any class.
  ENDS_FOR_ANOTHER = [
    "raise \"no\" if y.nil?\nx.to_s", "raise \"no\" unless x.to_s == \"a\"\n1", "refuse if y\n[1].each { x.to_s }", "z = x.to_s\nraise \"no\" if z.nil?\nz"
  ].freeze

  def test_a_body_that_ends_for_another_reason
    source = ->(body) { "class Q\n  def m(x, y = nil)\n#{body}\n  end\n  def refuse = raise(\"no\")\nend\n" }
    assert_equal ENDS_FOR_ANOTHER, ENDS_FOR_ANOTHER.select { any(source.call(_1), { refuse: ["::Q#refuse"] }).takes?("::Q#m", 0) }
  end

  # A method that the body calls may end the run for a reason of its own,
  # which is this value's only where the call gets what was found out of it.
  def test_a_method_that_may_end_the_run_for_a_reason_of_its_own
    source = ->(body) { "class Q\n  def m(x, y = nil)\n#{body}\n  end\n  def load(z = 1) = (raise(\"no\") if rand > 2)\n  def check!(z = 1) = load\n  def stop\n    rand\n    raise \"no\"\n  end\nend\n" }
    reached = { load: ["::Q#load"], check!: ["::Q#check!"], stop: ["::Q#stop"] }
    apart = ["load if x\n1", "return 1 unless x\nload", "if x.nil?\n  check!(y)\nend\n1", "z = x.nil?\nload\nz ? 1 : 2", "x ? load(x) : 1"]
    assert_equal apart, apart.select { any(source.call(_1), reached).takes?("::Q#m", 0) }
    from = [
      "stop unless x\n1", "load(x.nil?)", "z = x.nil?\nload(z)", "z = x.nil?\nw = !z\ncheck!(w)", "z, w = x.nil?, 1\nload(z)", "@z = x.nil?\nload", "y.z = x.nil?\nload", "load(z: x.nil?)", "load(*[x.nil?])",
      "x.nil?.load", "load { x.nil? }\nstop"
    ]
    assert_equal [], from.select { any(source.call(_1), reached).takes?("::Q#m", 0) }
  end

  def test_what_every_object_answers_asks_nothing
    assert_equal FREE, FREE.select { takes?(_1) }
  end

  def test_any_other_read_settles_nothing
    assert_equal [], ASKS.select { takes?(_1) }
  end

  def test_a_comparison_that_takes_any_object
    source = "class Q\n  def m(x, y) = y == x\n  def n(x, y) = y != x\nend\n"
    texts = { "q.rb" => source }
    targets = ->(_, _) { [] }
    needs = Sigfactory::Needs.new(texts, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(_) { true }, equals: ->(path, call) { path == "q.rb" && call.name == :== })
    assert_equal [true, false], %w[m n].map { found.takes?("::Q##{_1}", 0) }
  end

  # A body that asks for a class first takes any value by itself. The lines
  # whose calls the checker has a class for are given here.
  def test_a_class_that_a_test_told
    source = <<~RUBY
      class Q
        def m(x) = x.is_a?(String) &&
          x.start_with?("a")
        def late(x)
          x.strip
          x.is_a?(String)
        end
        def hands(x) = x.is_a?(String) &&
          lib.go(1, x)
        def handed(x) = x.is_a?(String) &&
          lib.go(x, a: x)
        def app(x) = x.is_a?(String) &&
          needy(x)
        def needy(x) = x.name
        def keeps(x) = x.is_a?(String) &&
          @x = x
        def filled(x)
          x ||= "a"
          x.strip
        end
        def named(x:) = x.is_a?(String) &&
          lib.go(x:)
      end
    RUBY
    told = [[3, nil], [9, 1], [11, 0], [13, 0], [19, nil], [22, "x"]]
    targets = ->(_, call) { call.name == :needy ? ["::Q#needy"] : [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(name) { EVERYONE.include?(name) }, narrowed: ->(_, call, place) { told.include?([call.location.start_line, place]) })
    assert_equal %w[m hands app named], %w[m late hands handed app needy keeps filled named].select { found.takes?("::Q##{_1}", _1 == "named" ? "x" : 0) }
  end

  def test_a_case_over_classes
    source = "class Q\n  def m(x)\n    case x\n    when String, ::Order then 1\n    else x\n    end\n  end\n  def n(x)\n    case x\n    when Money then 1\n    end\n  end\nend\n"
    targets = ->(_, _) { [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(_) { true }, classes: ->(name) { name == "Order" })
    assert_equal [true, false], %w[m n].map { found.takes?("::Q##{_1}", 0) }
  end

  # What `is_a?` takes is a class or a module, a library's too. A `case`
  # calls `===` of the class, which a library may write.
  def test_a_class_of_a_library
    source = "class Q\n  def m(x) = x.is_a?(Net::HTTPOK)\n  def n(x) = x.is_a?(HTTPOK)\n  def o(x) = x.is_a?(net)\n  def c(x)\n    case x\n    when Net::HTTPOK then 1\n    end\n  end\nend\n"
    targets = ->(_, _) { [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(_) { true }, kinds: ->(name) { name == "Net::HTTPOK" })
    assert_equal [true, false, false, false], %w[m n o c].map { found.takes?("::Q##{_1}", 0) }
  end

  # A body that ends where the hash does not hold the key takes the keys'
  # class.
  def test_a_key_of_a_hash
    source = "class Q\n  def m(x) = RATES[x]\n  def n(x)\n    raise \"no\" unless RATES[x]\n    1\n  end\n  def o(x)\n    rate = RATES[x]\n    raise \"no\" if rate.nil?\n    rate\n  end\n  def p(x) = rates[x]\nend\n"
    targets = ->(_, _) { [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(_) { true }, looks: ->(call) { call.receiver&.slice == "RATES" })
    assert_equal [true, false, false, false], %w[m n o p].map { found.takes?("::Q##{_1}", 0) }
  end

  # An element that a line writes: the key goes where PlainHashes says, the
  # value to whoever reads the element.
  def test_a_key_that_a_line_writes
    bodies = {
      "RATES[x] = 1" => true, "RATES[x] ||= 1" => true, "RATES[x] &&= 1" => true, "RATES[x] += 1" => true, "RATES[x] ||= x.to_s" => true, "y = x\n    RATES[y] ||= 1" => true,
      "RATES[1] = x" => false, "RATES[1] ||= x" => false, "RATES[x] ||= x" => false, "RATES[x] ||= [x]" => false, "RATES[x.size] ||= 1" => false, "RATES[[x]] ||= 1" => false,
      "rates[x] = 1" => false, "rates[x] ||= 1" => false, "x[1] ||= 1" => false, "RATES[x] ||= 1\n    raise unless RATES[x]" => false
    }
    targets = ->(_, _) { [] }
    bodies.each do |body, taken|
      needs = Sigfactory::Needs.new({ "q.rb" => "class Q\n  def m(x)\n    #{body}\n  end\nend\n" }, targets)
      found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(name) { name != "size" }, looks: ->(node) { node.receiver&.slice == "RATES" })
      assert_equal taken, found.takes?("::Q#m", 0), body
    end
  end

  # What such a line gives is the element, never its key.
  def test_what_a_line_that_writes_an_element_gives
    source = "class Q\n  def m(x) = n(x).upcase\n  def n(x) = RATES[x] ||= 1\n  def o(x) = p(x).upcase\n  def p(x) = x\nend\n"
    targets = ->(_, call) { %i[n p].include?(call.name) ? ["::Q##{call.name}"] : [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(name) { name != "upcase" }, looks: ->(node) { node.receiver&.slice == "RATES" })
    assert_equal [true, true, false, true], %w[m n o p].map { found.takes?("::Q##{_1}", 0) }
  end

  def test_what_the_checker_knows_a_class_for
    call = lambda do |line, type, kind: "typed", reached: ["::String#go"], arguments: [], keywords: {}|
      Sigfactory::Parameters::Call.new(**Sigfactory::Parameters::Call.members.to_h { [_1, nil] }, path: "q.rb", line:, name: "go", kind:, receiver_type: type, reached:, arguments:, keywords:)
    end
    calls = [call.(1, "::String"), call.(2, "untyped", kind: "untyped", reached: []), call.(3, "::Array[untyped]"), call.(4, "::String", arguments: [%w[lvar ::String], %w[lvar untyped]], keywords: { "a" => "::Order" }),
             call.(5, "::String"), call.(5, "untyped"), call.(6, "::String")]
    nodes = Prism.parse("x.go\n" * 6).value.statements.body
    told = Sigfactory::Interfaces.narrowed(calls, Set[["q.rb", 6]])
    assert_equal [true, false, false, true, false, false], nodes.map { told.call("q.rb", _1, nil) }
    assert_equal [true, false, true, false, false], [0, 1, "a", "b", 2].map { told.call("q.rb", nodes[3], _1) }
    refute told.call("other.rb", nodes[0], nil)
  end

  # The receiver's class says which `==` runs.
  def test_whose_comparison_takes_any_object
    call = ->(name, type, line, kind = "typed") { Sigfactory::Parameters::Call.new(**Sigfactory::Parameters::Call.members.to_h { [_1, nil] }, path: "q.rb", line:, name:, kind:, receiver_type: type, reached: [], arguments: [], keywords: {}) }
    types = ["::String", "(::String | nil)", "::Order", "\"a\"", "::Comparable", "(::String | ::Money)", "untyped"]
    calls = types.map.with_index(1) { |type, line| call.("!=", type, line, type == "untyped" ? type : "typed") }
    nodes = Prism.parse("y != x\n" * types.size).value.statements.body
    taken = ->(own) { Sigfactory::Interfaces.equals(calls, ["::Order"], ->(name) { own.include?(name) }).then { |equals| types.zip(nodes).select { |_, node| equals.call("q.rb", node) }.map(&:first) } }
    assert_equal types.first(4), taken.call([])
    assert_equal [], taken.call([:==])
    refute Sigfactory::Interfaces.equals([], [], ->(_) { false }).call("q.rb", nodes.first)
  end

  def test_a_method_that_hands_the_value_on_asks_what_the_other_asks
    source = <<~RUBY
      class Q
        def one(x) = two(1, x)
        def two(a, x) = three(b: x)
        def three(b:) = b.to_s
        def four(x) = five(x)
        def five(x) = x.name
        def round(x, n) = n.zero? ? x : again(x, n)
        def again(x, n) = round(x, n - 1)
        def lost(x) = gone(x)
        def twice(x) = two(x.to_s, five(x))
      end
    RUBY
    found = any(source, { two: ["::Q#two"], three: ["::Q#three"], five: ["::Q#five"], round: ["::Q#round"], again: ["::Q#again"] })
    names = %w[one two three four five round again lost twice]
    assert_equal %w[one two three round again], names.select { found.takes?("::Q##{_1}", _1 == "three" ? "b" : 0) }
    assert found.takes?("::Q#two", 1)
  end

  def test_a_value_handed_on_with_another_in_place_of_nil
    source = lambda do |argument|
      <<~RUBY
        class Q
          def one(x, y = nil) = two(1, #{argument})
          def two(a, x) = x.to_s
          def three(x, y = nil) = five(#{argument})
          def five(x) = x.name
        end
      RUBY
    end
    reached = { two: ["::Q#two"], five: ["::Q#five"] }
    ["x || 1", "y || x", "x && y", "x || y || x"].each do |argument|
      found = any(source.call(argument), reached)
      assert found.takes?("::Q#one", 0), argument
      refute found.takes?("::Q#three", 0), argument
    end
    ["x || x.name", "x.name || x", "x || [x]", "x || y.name(x)"].each { refute any(source.call(_1), reached).takes?("::Q#one", 0), _1 }
  end

  # A method may give back what it takes, so its answer is the value too.
  def test_a_method_that_gives_the_value_back
    source = lambda do |pick, body|
      "class Q\n  def m(x, y = nil)\n#{body}\n  end\n  def pick(x, y = nil)\n#{pick}\n  end\n  def far(x) = pick(x)\n  def keep(x) = [x]\nend\n"
    end
    reached = { pick: ["::Q#pick"], far: ["::Q#far"], keep: ["::Q#keep"] }
    takes = ->(pick, body) { any(source.call(pick, body), reached).takes?("::Q#m", 0) }
    gives = ["x", "return x if y\n1", "y ? 1 : x", "x || 1", "x ||= 1", "z = x\nz", "[x, 1]", "{ a: x }", "x.presence", "begin\n  1\nrescue ArgumentError\n  x\nend",
             "case y\nwhen 1 then x\nend", "return x if y\nx = 1\nx", "unless y\n  1\nelse\n  x\nend", "return [1, x]"]
    gives.each { |pick| refute takes.call(pick, "pick(x).name"), pick }
    ["1", "x.to_s", "x ? 1 : 2", "x\n1", "x = x.to_s\nx", "\"a \#{x}\"", "x.nil?", "return 1 if x\n2"].each { |pick| assert takes.call(pick, "pick(x).name"), pick }
    ["y = pick(x)\ny.name", "far(x).name", "keep(x).first.name", "@y = pick(x)", "y.name(pick(x))", "[1].map { pick(x) }", "y = far(x)\ny.presence.name"].each { |body| refute takes.call("x", body), body }
    ["pick(x)", "pick(x).to_s", "far(x) ? 1 : 2", "y = pick(x)\ny.to_s", "[pick(x)]", "x.is_a?(String)\npick(1).name"].each { |body| assert takes.call("x", body), body }
  end

  # Ruby gives what is assigned, whatever the method gives.
  def test_the_value_of_an_assignment_that_calls_a_method
    source = ->(body) { "class Q\n  def m(x, y = nil)\n#{body}\n  end\n  def put=(v)\n    1\n  end\n  def []=(at, v)\n    1\n  end\n  def ask(x) = self.put = x\nend\n" }
    takes = ->(body) { any(source.call(body), { "put=": ["::Q#put="], "[]=": ["::Q#[]="], ask: ["::Q#ask"] }).takes?("::Q#m", 0) }
    ["(self.put = x).name", "(self&.put = x).name", "y = self.put = x\ny.name", "y = self[1] = x\ny.name", "ask(x).name", "[1].map { self.put = x }", "(self.put ||= x).name", "(self[1] ||= x).name"].each { |body| refute takes.call(body), body }
    ["self.put = x", "self[1] = x\n1", "(self.put = x).to_s", "ask(x)", "(self[x] = 1).succ"].each { |body| assert takes.call(body), body }
  end

  # Where the other parameter is known to be true or false, only what runs
  # then counts.
  def test_where_a_flag_is_known
    where = ->(body, truth) { any("class Q\n  def m(x, y = nil)\n#{body}\n  end\nend\n").takes_where?("::Q#m", 0, 1, truth) }
    ["x.name if y", "x.name unless !y", "y ? x.name : x.to_s", "return x unless y\nx.name", "if (y)\n  x.name\nelse\n  1\nend", "y && x.name", "1 if y && x.name", "return 1 if !y\nx.name", "unless y\n  return\nend\nx.name"].each do |body|
      assert_equal [false, true], [where.call(body, true), where.call(body, false)], body
    end
    ["y || x.name", "x.name unless y", "return if y\nx.name", "if y\n  1\nelsif x.name\n  2\nend"].each { |body| assert_equal [true, false], [where.call(body, true), where.call(body, false)], body }
    # What the truth does not settle, or a value that may be another one.
    ["x.name if y.to_s", "x.name if y == 1", "y = 1\nx.name if y", "[1].each { |y| x.name if y }", "x.name", "begin\n  return unless y\nensure\n  x.name\nend", "x.name if y\n@x = x", "[1].each { return unless y }\nx.name"].each do |body|
      assert_equal [false, false], [where.call(body, true), where.call(body, false)], body
    end
  end

  def test_every_def_of_a_method_has_to_take_it
    source = "class Q\n  def m(x) = x.to_s\nend\nclass Q\n  def m(x) = x.name\nend\n"
    refute any(source).takes?("::Q#m", 0)
    refute any(source).takes?("::Q#other", 0)
  end

  def test_a_default_may_hold_a_parameter_before_it
    refute any("class Q\n  def m(x, y = x) = y.name\nend\n").takes?("::Q#m", 0)
    refute any("class Q\n  def m(x, y = x.name) = 1\nend\n").takes?("::Q#m", 0)
    assert any("class Q\n  def m(x, y = x) = y.to_s\nend\n").takes?("::Q#m", 0)
  end
end
