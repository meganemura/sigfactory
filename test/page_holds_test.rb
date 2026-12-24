# frozen_string_literal: true

require "test_helper"

# Which arguments of a template's calls are trusted. The rules that say so
# for the app's Ruby files have tests of their own, so each has one form here.
class PageHoldsTest < Minitest::Test
  PATH = "app/views/crates/index.html.erb.rb"
  # A rule that the workspace asks about every file: here it names nothing.
  Silent = Struct.new(:lines) do
    def affected(_calls, below:) = [below, lines]
    def found(_rows, _calls) = []
  end

  def test_a_plain_argument_keeps_its_type_at_the_template_own_path
    assert_equal ["::String"], types("pack(name)\n", "::String")
    assert_equal ["::Integer | nil"], types("pack(size)\n", "::Integer | nil")
    assert_equal "app/views/crates/index.html.erb", held("pack(name)\n", "::String").first.path
  end

  # A page may change a collection after the line that the checker typed it
  # at, and a class of sigfactory's own is no class of the app.
  def test_a_collection_and_a_class_of_sigfactory_give_no_type
    ["::Array[::Integer]", "::Hash[::Symbol, ::Integer] | nil", "[ ::Integer ]", "self", "::Sigfactory::Views::Crates", "::Set[::Integer]", "singleton(::Crate) | ::Sigfactory::AnyView"].each do |type|
      assert_equal ["untyped"], types("pack(value)\n", type), type
    end
  end

  def test_a_line_that_another_rule_holds_gives_no_type
    { "next" => "pack([1].map { |x| next if x; x }.first)\n", "a value of ||=" => "pack((@size ||= 1).succ)\n" }.each do |why, text|
      assert_equal ["untyped"], types(text, "::Integer"), why
    end
    assert_equal ["untyped"], types("pack(size)\n", "::Integer", replaced: Set[[PATH, 1]]), "a call that a def of the app may answer"
    assert_equal ["untyped"], types("pack(size)\n", "::Integer", written: Set[1]), "a local that a Binding may write"
  end

  def test_a_local_with_a_loose_write_gives_no_type_where_it_is_read
    text = "class Page; def page; size = any\npack(size)\nend; end"
    write = Sigfactory::Reassigned::LocalWrite.new(path: PATH, line: 1, column: 22, name: "size", type: "::Integer", loose: true)
    assert_equal ["untyped"], types(text, "::Integer", line: 2, writes: [write])
    assert_equal ["::Integer"], types(text, "::Integer", line: 2, writes: [write.with(loose: false)])
  end

  def types(...) = held(...).flat_map { _1.arguments.map(&:last) }

  def held(text, type, line: 1, writes: [], replaced: Set.new, written: Set.new)
    call = Sigfactory::Parameters::Call.new(path: PATH, line:, name: "pack", arguments: [["lvar", type]], keywords: {}, spread: nil, receiver: nil, receiver_type: "self", kind: "typed", reached: ["::CratesHelper#pack"])
    Sigfactory::PageHolds.new({ PATH => text }, { PATH => written }, pure: Set.new, replaced: Silent.new(replaced), overridden: Silent.new(Set.new),
                               tests: Sigfactory::ClassTests.new({}, [], ->(_) { false }), library: ->(_) { true }).calls([call], writes)
  end
end
