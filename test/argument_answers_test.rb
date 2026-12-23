# frozen_string_literal: true

require "test_helper"
require "sigfactory/argument_answers"

# Which defs answer what a call on their argument answers, and what is
# written for them.
class ArgumentAnswersTest < Minitest::Test
  Answers = Sigfactory::ArgumentAnswers

  def found(text) = Answers.scan(text).map { [_1.name, _1.parameter, _1.chain] }

  def test_the_defs_that_are_a_chain_of_calls_on_one_parameter
    {
      "def one(x) = x.name" => ["one", "x", [["name"]]], "def self.one(a, x:, b: 1) = x.name" => ["one", "x", [["name"]]], "def one(x)\n  x.strip.size\nend" => ["one", "x", [["strip"], ["size"]]],
      "def one(x) = x.fetch(:a).gsub(/b/, \"c\") + 2" => ["one", "x", [["fetch", ":a"], ["gsub", "::Regexp", "\"c\""], ["+", "2"]]], "def one(x) = x.select { |y| y.ok? }" => ["one", "x", [%w[select block]]],
      "def one(x) = x.take(2).each { next if _1 }" => ["one", "x", [%w[take 2], %w[each block]]]
    }.each { |text, row| assert_equal [row], found(text), text }
  end

  def test_another_body_argument_or_block_is_left_out
    [
      "def one(x) = x", "def one = x.name", "def one(x = nil) = x.name", "def one(*x) = x.name", "def one(**x) = x.name", "def one(&x) = x.name", "def one(x)\nend", "def one(x)\n  log\n  x.name\nend", "def one(x) = x&.name", "def one(x) = X.name(x)",
      "def one(x, y) = x.go(y)", "def one(x) = x.go(x)", "def one(x) = x.go(*[1])", "def one(x) = x.go(a: 1)", "def one(x) = x.go(\"\#{1}\")", "def one(x) = x.go('\#{a}')", "def one(x) = x.go(\"é\")", "def one(x) = x.go('a\"b')", "def one(x) = x.go('a\\\\b')", "def one(x) = x.go(:\"a b\")",
      "def one(x) = x.new", "def one(x) = x.send(:a)", "def one(x) = x.then { 1 }", "def one(x) = x.a = 1", "def one(x) = x[1]", "def one(x) = !x", "def one(x) = x == 1", "def one(x) = x.map { 1 }", "def one(x) = x.select(&:ok?)",
      "def one(x) = x.select { break 1 }", "def one(x) = x.select { return 1 }", "def one(x) = x.select { yield }", "def one(x) = x.select { binding }", "def one(x) = x.select { x }", "def one(x, y = x) = x.name", "def one(x, y = (return 1)) = x.name", "def one(x, y = 1, z: (return y if y)) = x.name",
      "def one(x) = x.name rescue 1", "def one(x)\n  x.name\nrescue\n  1\nend", "using Words\ndef one(x) = x.name", "def one(x) = x.na"[0..-3] + "("
    ].each { assert_empty found(_1), _1 }
  end

  # A name counts only on the classes that may answer it there.
  def test_the_names_whose_type_does_not_say_what_they_give
    signature = "class Module\n  def name: %a{implicitly-returns-nil} () -> String\nend\nclass Encoding\n  def name: () -> String\n  alias to_s name\nend\n" \
                "class Array[E]\n  def delete: [T] (E) { (E) -> T } -> (E | T)\n  def map: [T] () { (E) -> T } -> Array[T]\n  alias collect map\nend\nclass IO\n  def self.select: [X] (X) -> X\nend\nclass Late < Module\n  alias label name\nend\n"
    unsaid = Sigfactory::Declarations.unsaid([signature])
    assert_equal({ "name" => Set["::Module"], "delete" => Set["::Array"], "map" => Set["::Array"], "collect" => Set["::Array"], "select" => Set["singleton(::IO)"], "label" => Set["::Late"] }, unsaid)
    ask = ->(names, text: true, object: true) { Answers.unsaid?(names.map { [_1] }, unsaid, %w[::String ::Object], text: text, object: object) }
    [%w[to_s strip delete upcase], %w[strip], %w[select], %w[name]].each { refute ask.(_1), _1 }
    [%w[delete], %w[strip delete], %w[to_s split delete], %w[size name], %w[size select]].each { assert ask.(_1), _1 }
    [%w[select], %w[name]].each { assert ask.(_1, object: false), _1 }
    assert ask.(%w[to_s delete], text: false)
    [["class A\n  def to_s: () -> String\nend", true], ["class A\n  def to_s: () -> \"a\"\n          | (Integer) -> ::String\nend", true], ["class A\n  def to_s: () -> Symbol\nend", false], ["class A\n  attr_reader to_s: String\nend", false]].each { |text, all| assert_equal all, Sigfactory::Declarations.text?([signature, text], :to_s), text }
  end

  def test_the_type_of_one_class
    ["untyped", "nil", "::String", "::Array[(::Integer | nil)]", "::A::B", "singleton(::A)"].each { assert Answers.one?(_1), _1 }
    ["(::String | nil)", "::String?", "(::Order & ::Up::New)", "bool", "self", "top", "::Up::json", "::Up::_Each[::String]", "[::A, ::B]", "(::Array[::A] | ::Array[::B])", "::Array[::A] & ::Array[::B]"].each { refute Answers.one?(_1), _1 }
  end

  def test_each_method_has_an_interface_of_its_own
    rows = [["::Desk", "a?", false], ["::Desk", "a!", false], ["::Desk", "a?", true], ["::Up::Desk", "+", false]].map { |owner, name, singleton| Answers::Row.new(owner: owner, name: name, singleton: singleton, parameter: "x", chain: [["strip"], ["gsub", "\"a\"", "::Regexp"], %w[each block]]) }
    names = Answers.names(rows)
    assert_equal 4, names.values.uniq.size
    declared = Answers.declarations(rows)
    RBS::Parser.parse_signature(declared)
    assert_equal 12, declared.scan("interface ").size
    names.each_value { assert Answers.type?(Answers.type(_1)) }
    assert_includes Answers.declarations([rows.last]), "    def gsub: (\"a\", ::Regexp) -> _Answers_Up_Desk____then2[Answer]\n"
    assert_nil Answers.declarations([])
  end

  # The callers have the types of their own objects, and a method keeps
  # `untyped` where a caller that runs would be refused, where a name of the
  # chain has type parameters of its own, and where the app answers it.
  def test_a_project_whose_callers_get_their_own_types
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), <<~APP)
        class Label < String
          def upcase = 1
        end

        class Late
          def method_missing(name, ...) = name == :chars ? 1 : super
          def respond_to_missing?(...) = true
        end

        class Desk
          def tidy(text) = text.strip
          def loud(text) = text.upcase
          def letters(text) = text.chars
          def size_of(text) = text.strip.size
          def part(text) = text.slice("a")
          def first_of(list) = list.first
          def mapped(list) = list.flat_map { 1 }
          def again(value) = value.dup
          def self.wide(text:) = text.swapcase
          def either(text) = text.next
          def fresh(list) = list.last
          def through(text) = text.tidy("a")
          def nested(list) = list.min
          def copy(value) = value.dup
          def alone(text) = text.strip
          def handed(text) = text.reverse
          def go
            Desk.new.tidy("a").upcase
            size_of("a").succ
            letters(Late.new)
            either(["a"].first)
            either("a")
            nested(fresh([[1], [2]]))
            fresh([Desk.new]).tidy("a")
            copy(part("a"))
            through(Desk.new)
            loud(Label.new("a"))
            first_of([1])
            part("a")
            again("a")
            Desk.wide(text: "a").size
            ["a"].map(&method(:handed))
            send(:tidy, "a")
          end
        end
      APP
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      ENV["SIGFACTORY_ARGUMENT_ANSWERS"] = "1"
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      types = Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sort.flat_map { File.readlines(_1) }.grep(/def .*\[Answer\] \(/).map { _1.strip.sub("?{ (?) -> untyped } ", "") }
      assert_equal [
        "wrote the caller's own type for 6 methods that return what a call on an argument gives",
        "def again: [Answer] (::Sigfactory::_Answers_Desk_again[Answer] value) -> Answer",
        "def nested: [Answer] (::Sigfactory::_Answers_Desk_nested[Answer] list) -> Answer",
        "def part: [Answer] (::Sigfactory::_Answers_Desk_part[Answer] text) -> Answer",
        "def size_of: [Answer] (::Sigfactory::_Answers_Desk_size_of[Answer] text) -> Answer",
        "def tidy: [Answer] (::Sigfactory::_Answers_Desk_tidy[Answer] text) -> Answer",
        "def self.wide: [Answer] (text: ::Sigfactory::_Answers_Desk_wide[Answer]) -> Answer"
      ], [out[/^wrote.*argument.*$/], *types]
      # The next run reads what this one decided.
      signatures = -> { Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sort.to_h { [_1, File.read(_1)] } }
      before = signatures.call
      status, = Shop.sigfactory(root, "rbs")
      assert_equal [0, before], [status, signatures.call]
      ENV.delete("SIGFACTORY_ARGUMENT_ANSWERS")
      Shop.sigfactory(root, "rbs")
      assert_empty signatures.call.values.join.scan("Answer")
    end
  ensure
    ENV.delete("SIGFACTORY_ARGUMENT_ANSWERS")
  end
end
