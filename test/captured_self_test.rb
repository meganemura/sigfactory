# frozen_string_literal: true

require "test_helper"
require "sigfactory/captured_self"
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

  def test_the_defs_with_a_return_in_a_block
    text = "def a = 1\ndef b\n  each { return self }\nend\ndef c\n  return self\nend\ndef d\n  -> { return self }\nend\n"
    assert_equal(Set[2, 8], C.scan(text).returns)
  end

  def test_the_methods_a_signature_gives_a_block_of_another_self
    assert_equal(Set[:on, :put, :go?], C.changers(<<~RBS))
      class Q
        def on: () { () [self: Other] -> void } -> void
        def self.put: (Integer) -> void
                    | () { () [self: Other] -> void } -> void
        def `go?`: () { () [self: singleton(::Other)] -> void } -> void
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
