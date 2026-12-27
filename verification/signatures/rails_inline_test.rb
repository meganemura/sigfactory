# frozen_string_literal: true

# Synthetic sources exercise the inventory without a Rails checkout or boot.
require "minitest/autorun"
require_relative "rails_inline"

class RailsInlineTest < Minitest::Test
  def rows(text) = RailsInline::Source.new(text, "lib/paper.rb").rows

  def test_owner_visibility_and_overloads
    found = rows(<<~RUBY)
      module Paper
        class Sheet
          #: () -> String
          #: (Integer) -> String
          def fold(n = 1) = "fold"
          #: () -> void
          def self.pack = nil
          class << self
            #: () -> void
            def seal = nil
          end
          private_class_method :seal
          private
          #: () -> bool
          def marked? = true
          #: () -> void
          def hide = nil # :nodoc:
        end
      end
    RUBY
    assert_equal %w[Paper::Sheet#fold Paper::Sheet::<<self#pack Paper::Sheet::<<self#seal Paper::Sheet#marked? Paper::Sheet#hide], found.map { _1[:key] }
    assert_equal %i[public public private private nodoc], found.map { _1[:visibility] }
    assert_equal ["() -> String", "(Integer) -> String"], found.first[:types]
    assert_empty found.flat_map { _1[:invalid] }
  end

  def test_attribute_and_module_copy
    found = rows(<<~RUBY)
      module Paper
        attr_accessor :size #: Integer
        #: () -> String
        def label = "page"
        module_function :label
      end
    RUBY
    assert_equal %w[Paper#size Paper#size= Paper::<<self#label], found.map { _1[:key] }
    assert_equal ["(Integer) -> Integer"], found[1][:types]
    assert_equal :attribute, RailsInline::Snapshot.compare(found.first, {})
  end

  def test_unresolved_and_bad_annotations_remain_visible
    found = rows(<<~RUBY)
      module Paper
        #: () -> Integer
        VALUE = 1
        class_eval do
          #: () -> ???
          def fold = nil
        end
        TEXT = "#: a string"
      end
    RUBY
    assert_equal %i[unknown unattached], found.map { _1[:visibility] }
    assert_equal ["() -> ???"], found.first[:invalid]
    assert_raises(ArgumentError) { rows("class Sheet") }
  end

  def test_only_a_unique_definition_with_same_parameters_and_body_matches
    method = ->(source) { rows("class Sheet\n#{source}\nend").first }
    source = method.call("def fold(size: 2) = size")
    compare = ->(*others) { RailsInline::Snapshot.compare(source, RailsInline::Snapshot.index(others)) }
    assert_equal :same, compare.call(method.call("# comment\ndef fold(size:  2) = size # more"))
    assert_equal :changed, compare.call(method.call("def fold(size: 3) = size"))
    assert_equal :changed, compare.call(method.call("def fold(size: 2) = size + 1"))
    assert_equal :visibility, compare.call(method.call("private\ndef fold(size: 2) = size"))
    assert_equal :ambiguous, compare.call(source, source)
    assert_equal :absent, compare.call
    assert_equal :unknown, compare.call(source.merge(digest: nil))
  end

  def test_snapshot_changes_ignore_line_numbers_and_retain_duplicates
    fold = rows("class Sheet\n#: () -> String\ndef fold = 'a'\nend").first
    assert_empty RailsInline.changes([fold], [fold.merge(line: 20)])
    changed = RailsInline.changes([fold], [fold.merge(types: ["() -> Symbol"])])
    assert_equal [:changed], changed.map { _1[:status] }
    assert_equal [:removed], RailsInline.changes([fold], []).map { _1[:status] }
    assert_equal [:added], RailsInline.changes([], [fold]).map { _1[:status] }
    assert_equal [fold, fold].size, RailsInline.changes([fold], [fold, fold]).first[:after].size
  end

  def test_named_visibility_changes_with_string_and_symbol_arguments
    text = "class Paper\n#: () -> Integer\ndef size = 1\n"
    public_rows = rows(text + "end")
    [":size", "'size'", '"size"'].each do |name|
      private_rows = rows(text + "private #{name}\nend")
      assert_equal :private, private_rows.first[:visibility]
      assert_equal :private, rows(text + "private [#{name}]\nend").first[:visibility]
      assert_equal :visibility, RailsInline::Snapshot.compare(public_rows.first, RailsInline::Snapshot.index(private_rows))
      assert_equal [:changed], RailsInline.changes(public_rows, private_rows).map { _1[:status] }
      assert_equal :public, rows(text + "private :size\npublic #{name}\nend").first[:visibility]
      assert_equal :protected, rows(text + "protected #{name}\nend").first[:visibility]
      assert_equal :private, rows(text.sub("def size", "def self.size") + "private_class_method #{name}\nend").first[:visibility]
      assert_equal "Paper::<<self#size", rows(text.sub("class", "module") + "module_function #{name}\nend").first[:key]
    end
  end
end
