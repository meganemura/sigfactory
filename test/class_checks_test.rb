# frozen_string_literal: true

require "test_helper"
require "sigfactory/class_checks"
require "sigfactory/needs"

# What a check of a parameter's class says: each run of the body that ends
# without an exception had a value of that class. The rows of FORMS are run
# too, with a value of each kind, so Ruby decides what comes back.
class ClassChecksTest < Minitest::Test
  Checks = Sigfactory::ClassChecks
  Needs = Sigfactory::Needs

  OWN = Set["Q", "User", "Q::Inner", "Admin::User", "Admin", "Admin::Desk"].freeze
  LIBRARY = %w[String Array Hash Session Time NilClass FalseClass Integer Comparable].freeze
  PARAMETERS = { "Array" => 1, "Hash" => 2 }.freeze

  def checks(texts, **given)
    Checks.new(texts, own: OWN, known: ->(name) { LIBRARY.include?(name) }, apart: %w[Time Object], shadowed: %w[Session], parameters: ->(name) { PARAMETERS.fetch(name, 0) }, **given)
  end

  # The class that each of a value, nil, and false is asked for.
  def asked(body, head: "x, y = nil", owner: "class Q", key: "::Q#m", others: {}, **given)
    text = "#{owner}\n  def m(#{head})\n#{body.gsub(/^/, "    ")}\n  end\n#{"end\n" * owner.scan(/\b(?:class|module)\b/).size}"
    assert Prism.parse(text).success?, text
    texts = { "q.rb" => text, **others }
    Needs.new(texts, ->(_, _) { [] }, checks: checks(texts, **given)).of(key, 0).transform_values { |found| found.keys.grep(/\A::/) }
  end

  def value(...) = asked(...).fetch(:value)

  def test_a_negation_the_application_can_replace_is_no_class_check
    ["User === x", "x.is_a?(User)", "x.kind_of?(User)", "(User === x)", "(x.is_a?(User))"].each do |test|
      ["raise if !(#{test})", "raise if not(#{test})", "raise unless !!(#{test})", "raise if y || !(#{test})"].each do |line|
        assert_empty value(line, negation: false), line
      end
      assert_equal %w[::User], value("raise unless #{test}", negation: false)
    end
  end

  User = Class.new
  FORMS = {
    "raise unless User === x" => [%w[::User], []],
    "raise TypeError, \"no\" unless User === x" => [%w[::User], []],
    "raise unless x.is_a?(User)" => [%w[::User], []],
    "raise unless x.kind_of?(User)" => [%w[::User], []],
    "raise unless (User === x)" => [%w[::User], []],
    "raise if !(User === x)" => [%w[::User], []],
    "raise if !x.is_a?(User)" => [%w[::User], []],
    "User === x or raise" => [%w[::User], []],
    "User === x || raise(TypeError)\nx" => [%w[::User], []],
    "!x.is_a?(User) and raise" => [%w[::User], []],
    "if User === x\n  1\nelse\n  raise\nend" => [%w[::User], []],
    "raise unless User === x\nraise unless String === y || y.nil?" => [%w[::User], []],
    "raise unless User === x && (y.nil? || String === y)" => [%w[::User], []],
    "raise if y || !(User === x)" => [%w[::User], []],
    "raise unless x.nil? || User === x" => [%w[::User], [nil]],
    "raise unless NilClass === x || User === x" => [%w[::User], [nil]],
    "raise unless User === x || x.nil?" => [%w[::User], [nil]],
    "return if x.nil?\nraise unless User === x" => [%w[::User], [nil]],
    "raise unless x.nil?" => [[], [nil]],
    # Some run goes on with another value.
    "return unless User === x" => [[], [nil, false, "a"]],
    "User === x" => [[], [nil, false, "a"]],
    "raise if User === x" => [[], [nil, false, "a"]],
    "raise unless User === y" => [[], []],
    "raise unless User === x || y.nil?" => [[], [nil, false, "a"]],
    "raise unless User === x\nrescue RuntimeError\n  1" => [[], [nil, false, "a"]],
    "(raise unless User === x) rescue 1" => [[], [nil, false, "a"]],
    "@n = @n.to_i + 1\nraise unless User === x\nrescue RuntimeError\n  x = User.new\n  retry" => [[], [nil, false, "a"]],
    "begin\n  raise unless User === x\nrescue RuntimeError\n  x = User.new\n  retry\nend" => [[], [nil, false, "a"]],
    "o = x\nbegin\n  raise unless User === o\nrescue RuntimeError\n  o = User.new\n  retry\nend" => [[], [nil, false, "a"]],
    "x.go\nrescue NoMethodError\n  x = Class.new { def go = 1 }.new\n  retry" => [[], [nil, false, "a"]],
    "[1].each do\n  unless User === x\n    x = User.new\n    redo\n  end\nend" => [[], [nil, false, "a"]],
    "raise unless User === x\nrescue ArgumentError\n  retry" => [%w[::User], []],
    "[].each { raise unless User === x }" => [[], [nil, false, "a"]],
    "-> { raise unless User === x }" => [[], [nil, false, "a"]],
    "raise unless User === x if y" => [[], [nil, false, "a"]],
    "y || (raise unless User === x)\n1 if y" => [[], []],
    # Another value stands in the name by then.
    "x = User.new\nraise unless User === x" => [[], [nil, false, "a"]],
    "x ||= User.new\nraise unless User === x" => [%w[::User], [nil, false]],
    "raise unless (x = User.new) && User === x" => [[], [nil, false, "a"]],
    # One of two classes has no one name here, and what a method gives has none either.
    "raise unless User === x || String === x" => [[], ["a"]],
    "raise unless User === (x || User.new)" => [[], [nil, false]],
    "raise unless User == x.class" => [[], []]
  }.freeze

  def test_the_class_that_every_run_which_goes_on_has
    FORMS.each do |body, (type, passed)|
      found = asked(body)
      assert_equal type, found.fetch(:value), body
      given = Class.new { class_eval("def m(x, y = nil)\n#{body}\nend", __FILE__, __LINE__) }.new
      went = [nil, false, "a"].select do |each|
        given.m(each)
        true
      rescue RuntimeError, TypeError, NoMethodError
        false
      end
      assert_equal passed, went, body
      next if type.empty?

      # A value that goes on is never one that the class leaves out.
      assert_empty found.fetch(:null), body if went.include?(nil)
      assert_empty found.fetch(:falsy), body if went.include?(false)
      assert_equal type, found.fetch(:null), body unless went.include?(nil)
      assert_equal type, found.fetch(:falsy), body unless went.include?(false)
    end
  end

  # Where every run of a nil raises, nothing is asked of it, as with
  # `raise if x.nil?`: the type is wider there than it could be, and true.
  def test_a_nil_that_only_raises
    assert_equal({ value: %w[::User], null: [], falsy: %w[::User] }, asked("raise unless x&.is_a?(User)"))
    assert_equal({ value: %w[::User], null: [], falsy: %w[::User] }, asked("raise if x.nil?\nraise unless User === x"))
  end

  def test_a_check_ahead_of_all_else_comes_first
    first = lambda do |body|
      text = "class Q\n  def m(x, y)\n#{body}\n  end\nend\n"
      Needs.new({ "q.rb" => text }, ->(_, _) { [] }, checks: checks({ "q.rb" => text })).of("::Q#m", 0).fetch(:value)["::User"]
    end
    assert first.("raise unless User === x")
    assert first.("raise unless String === y\nraise unless User === x\ny.go")
    refute first.("y.go\nraise unless User === x")
    refute first.("raise unless y.go && User === x")
  end

  def test_a_collection_says_nothing_of_what_it_holds
    assert_equal %w[::Array[untyped]], value("raise unless Array === x")
    assert_equal ["::Hash[untyped, untyped]"], value("raise unless Hash === x")
  end

  # The constant is the one that Ruby finds from the def.
  def test_the_class_that_the_name_stands_for
    assert_equal %w[::Q::Inner], value("raise unless Inner === x")
    assert_equal %w[::User], value("raise unless ::User === x")
    assert_equal %w[::Admin::User], value("raise unless User === x", owner: "module Admin\nclass Desk", key: "::Admin::Desk#m")
    assert_equal %w[::User], value("raise unless User === x", owner: "class Admin::Desk", key: "::Admin::Desk#m")
    assert_equal %w[::Admin::User], value("raise unless Admin::User === x")
    # A module above a class of the app holds another Session.
    assert_empty value("raise unless Session === x")
    assert_equal %w[::Session], value("raise unless ::Session === x")
    # Nothing says what these are, or that the booted app has the class around.
    assert_empty value("raise unless Unknown === x")
    assert_empty value("raise unless self.class::User === x")
    assert_empty value("raise unless User === x", owner: "class Other", key: "::Other#m")
    # A text that no boot ran gives the name another class, or may.
    ["class Q::User; end", "class Q\n  User = Guest\nend", "User = Guest", "Q.const_set(:User, Guest)", "Object.const_set(name, Guest)", "stub_const(\"User\", Guest)", "Object.send(:remove_const, :User)"].each do |text|
      assert_empty value("raise unless User === x", others: { "b.rb" => text }), text
    end
    # So may a new class, or a value that is none.
    ["Struct.new(:a)", "Class.new", "Data.define(:a)", "/a/", "->(_) { true }", "\"a\"", "(1..3)"].each do |made|
      assert_empty value("raise unless User === x", others: { "b.rb" => "class Q\n  User = #{made}\nend" }), made
      assert_empty value("raise unless User === x", others: { "b.rb" => "Q.class_eval \"User = #{made.delete("\"")}\"" }), made
    end
    assert_empty value("raise unless User === x", others: { "b.rb" => "class Q\n  User, Other = Guest, 1\nend" })
    # The class itself may be made so.
    assert_equal %w[::User], value("raise unless User === x", others: { "b.rb" => "User = Struct.new(:a)" })
    assert_empty value("raise unless User === x", others: { "b.rb" => "User = Struct.new(:a)\nUser = Struct.new(:b)" })
    # A module that comes in later may bring one.
    assert_equal %w[::User], value("raise unless User === x", inside: ["Names::User"], later: Set["Other"])
    assert_empty value("raise unless User === x", inside: ["Names::User"], later: Set["Names"])
    assert_empty value("raise unless User === x", inside: ["Names::User"], later: nil)
    assert_equal %w[::User], value("raise unless ::User === x", inside: ["Names::User"], later: nil)
    assert_equal %w[::User], value("raise unless User === x", others: { "b.rb" => "class User\n  def go = 1\nend" })
  end

  # What the class or the value answers may be no answer of Ruby's own.
  def test_a_check_that_another_method_answers
    assert_empty value("raise unless Time === x")
    assert_empty value("raise unless Object === x")
    assert_empty value("raise unless x.is_a?(Integer)")
    assert_equal %w[::Integer], value("raise unless Integer === x")
    assert_empty value("raise unless User === x", equal: false)
    assert_equal %w[::User], value("raise unless x.is_a?(User)", equal: false)
    assert_empty value("raise unless x.is_a?(User)", asked: [:nil?])
    assert_equal %w[::User], value("raise unless User === x", asked: [])
    # x.nil? then says nothing, so an object of any class may pass.
    assert_empty value("raise unless x.nil? || User === x", asked: %i[is_a? kind_of?])
    assert_equal %w[::User], value("raise unless NilClass === x || User === x", asked: [])
    assert_empty value("raise unless User === x", owner: "using Later\nclass Q")
  end

  def test_which_checks_stand_on_the_premise
    leans = ->(body, types = ["::User"]) { Checks::Asked.new({ "q.rb" => "class Q\n  def m(x, y)\n#{body}\n  end\n  def ask(z) = (raise unless z.is_a?(User))\n  def far(z) = ask(z)\nend\n" }).leans?("q.rb", 2, "x", types) }
    assert leans.("raise unless x.is_a?(User)")
    assert leans.("raise unless User === x || x.nil?")
    refute leans.("raise unless User === x")
    refute leans.("raise unless y.is_a?(User) && User === x")
    refute leans.("raise unless User === x\nx.is_a?(String)")
    # Through a local, and in a method that the value is handed on to.
    assert leans.("other = x\nraise unless other.is_a?(User)")
    assert leans.("ask(x)")
    assert leans.("far(x)")
  end
end
