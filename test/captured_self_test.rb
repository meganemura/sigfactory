# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/captured_self"
require "sigfactory/declarations"
require "hegel"

# Where the checkers' word self may mean another object, and what another
# owner's signature says in its place, as Workspace, Results, and
# Signatures ask it.
class CapturedSelfTest < Minitest::Test
  include Hegel::Syntax::Methods
  C = Sigfactory::CapturedSelf

  def held(body, types = {}) = C.scan("def to\n#{body}\nend\n").captures.map { C.held?(_1, types) }

  def test_a_local_that_a_block_with_another_self_reads
    [
      "me = self\nother.instance_eval { me }", "me = self\nother.instance_exec(1) { |x| x.each { me } }", "me = self\nClass.new { me }", "me = self\n::Struct.new(:a) { me }",
      "me = self\nOther.define_method(:a) { me }"
    ].each do |body|
      assert_equal([true], held(body, { [2, 0] => "self" }), body)
      assert_equal([true], held(body, { [2, 0] => "::Array[self]" }), body)
      assert_equal([false], held(body, { [2, 0] => "::Q" }), body)
    end
  end

  def test_a_parameter_of_a_block_counts_whatever_its_type
    assert_equal([true], held("tap { |me| other.instance_eval { me } }"))
    assert_equal([true], held("each { |(a, *me)| other.instance_eval { me } }"))
  end

  def test_a_local_of_the_block_itself_and_a_block_on_the_same_self_are_no_capture
    ["other.instance_eval { me = self; me }", "me = self\neach { me }", "me = self\nother.instance_eval { 1 }", "me = self\nQ.new { me }", "me = self\n-> { me }"]
      .each { assert_empty(held(_1), _1) }
  end

  def test_a_method_the_caller_names_counts
    text = "def to\n  me = self\n  other.on { me }\nend\n"
    assert_empty(C.scan(text).captures)
    assert_equal(1, C.scan(text, C::CHANGES | [:on]).captures.size)
  end

  def test_a_local_from_outside_that_a_block_writes
    assert_equal([true], held("x = 1\nother.on { x = self }\nx", { [3, 11] => "self" }))
    assert_equal([true], held("x = 1\nother.on { [1].each { x = self } }\nx", { [3, 22] => "self" }))
    assert_equal([false], held("x = self\nother.on { x = 1 }\nx", { [2, 0] => "self", [3, 11] => "::Integer" }))
    assert_empty(held("other.on { x = self }", { [2, 11] => "self" }))
  end

  def test_a_lambda_handed_to_a_method_the_caller_names
    text = "def to\n  me = self\n  other.on(if: -> { me })\nend\n"
    assert_empty(C.scan(text).captures)
    assert_equal(1, C.scan(text, C::CHANGES | [:on]).captures.size)
  end

  def copies(text, types = []) = C.scan(text).copies.select { C.class?(_1, types) }.map(&:line)

  def test_the_defs_that_copy_a_class
    ["class Q\n  def self.a = dup\nend", "class Q\n  class << self\n    def a = self.clone\n  end\nend", "module Q\n  def a = dup\nend", "class Class\n  def a = dup\nend",
     "class Q\n  def a = Q.then(&:dup)\nend", "class Q\n  def a = Q.send(\"clone\")\nend", "Q.class_eval do\n  def a = dup\nend"].each { refute_empty(copies(_1), _1) }
    ["class Q\n  def a = dup\nend", "module M\n  class Q\n    def a = self.dup\n  end\nend", "class Q\n  def a = b.dup\nend"].each { assert_empty(copies(_1), _1) }
    taken = "class Q\n  def a = b.dup\nend"
    ["singleton(::Q)", "class", "::Class", "::Module | nil"].each { assert_equal([2], copies(taken, [_1]), _1) }
    assert_equal([2], copies("class Q\n  def self.a = b.dup\nend", ["self"]))
    ["::Q", "self", "::Classy", "::Module::Q", "{ class: ::Q }", nil].each { assert_empty(copies(taken, [_1])) }
  end

  def test_the_defs_with_a_return_in_a_block
    text = "def a = 1\ndef b\n  each { return self }\nend\ndef c\n  return self\nend\ndef d\n  -> { return self }\nend\n"
    assert_equal(Set[2, 8], C.scan(text).returns)
  end

  def test_the_methods_a_signature_gives_a_block_of_another_self
    assert_equal(Set[:on, :put, :go?, :far, :kept, :at, :off], Sigfactory::Declarations.other_selves([<<~RBS, "class R\n  alias at on\n  alias self.off self.at\n  alias no plain\nend\n"]))
      class Q
        def on: () { () [self: Other] -> void } -> void
        def self.put: (Integer) -> void
                    | () { () [self: Other] -> void } -> void
        def `go?`: () { () [self: singleton(::Other)] -> void } -> void
        def far: () {
          () [ self : Other ] -> void
        } -> void
        def kept: (?run: ^() [self: Other] -> void) -> void
        def plain: () { (self) -> void } -> self
      end
    RBS
  end

  def test_the_word_and_what_stands_in_its_place
    ["self", "self?", "self | nil", "::Array[self]", "[self, ::Integer]", "{ me: self }", "instance", "^(self) -> void"].each { assert(C.said?(_1), _1) }
    ["::Self", ":self", "{ self: ::Integer }", "::Q::self_made", "myself", "singleton(::Q)", "{ ?class: ::Q }"].each { refute(C.said?(_1), _1) }
    assert_equal("::Array[::Q] | nil", C.copied("::Array[self] | nil", "::Q"))
    assert_equal("singleton(::Q)", C.copied("self", "singleton(::Q)"))
    assert_equal("::Integer", C.copied("::Integer", "::Q"))
    assert_nil(C.copied("instance", "::Q"))
    assert_nil(C.copied("self | \"self\"", "::Q"))
  end

  # Whatever a type is built of, its copy says no self, and is the type the
  # same parts make with the class in place of the word.
  def test_a_copy_is_the_type_built_with_the_class
    Hegel.test do |tc|
      parts = tc.draw(arrays(sampled_from(["self", "::Integer", "nil", ":self", "::Self"]), min_size: 1, max_size: 4))
      form = tc.draw(sampled_from([->(all) { all.join(" | ") }, ->(all) { "[#{all.join(", ")}]" }, ->(all) { "{ self: #{all.first}, a: #{all.last} }" }, ->(all) { "::Hash[::Symbol, #{all.join(" | ")}]" }]))
      copy = C.copied(form.call(parts), "::Q")
      assert_equal(form.call(parts.map { _1 == "self" ? "::Q" : _1 }), copy)
      refute(C.said?(copy.to_s))
    end
  end
end
