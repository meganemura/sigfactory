# frozen_string_literal: true

# Synthetic sources exercise the inventory without a Rails checkout or boot.
require "minitest/autorun"
require_relative "rails_inline"

class RailsInlineTest < Minitest::Test
  def rows(text) = RailsInline::Source.new(text, "lib/paper.rb").rows

  def test_local_constants_compare_assignments_in_the_same_file_by_spelling
    source = {}
    target = {}
    row = RailsInline::Source.new(<<~RUBY, "lib/paper.rb", constants: source).rows.first
      class Paper
        KEYS = [:title]
        LIMIT = 1
        EXTRA = 2
        Sheet::SIZE = 3
        #: () -> Integer
        def size(limit = LIMIT)
          [KEYS, KEYS, EXTRA, OLD, Other::SIZE, Remote::VALUE]
          limit
        end
      end
    RUBY
    RailsInline::Source.new(<<~RUBY, "lib/paper.rb", constants: target)
      class Paper
        LIMIT=1 # moved
        KEYS = [:title, :name]
        OLD = 0
        Sheet::SIZE = 3
        Other::SIZE = 4
      end
    RUBY
    RailsInline::Source.new("VALUE = 0", "lib/other.rb", constants: target)
    hints = RailsInline.local_constants(row, source, target)
    assert_equal 5, hints.size
    assert_equal({KEYS: :changed, LIMIT: :same_syntax, EXTRA: :source_only, OLD: :target_only, SIZE: :ambiguous},
      hints.to_h { [_1[:name], _1[:status]] })
    assert_includes hints, {name: :KEYS, status: :changed, source_lines: [2], target_lines: [3]}
    assert_equal [5, 6], hints.find { _1[:name] == :SIZE }.fetch(:target_lines)
    source.fetch(["lib/paper.rb", :LIMIT]).first.delete(:digest)
    assert_equal :unknown, RailsInline.local_constants(row, source, target).find { _1[:name] == :LIMIT }.fetch(:status)
    refute rows("class Paper; def size = LIMIT; end").first.key?(:reads)
  end

  def test_visibility_cannot_turn_another_singleton_into_the_owner
    found = rows(<<~RUBY)
      class Paper
        def self.fold = 1
        OTHER = self.dup
        class << OTHER
          private :fold
          public
          #: () -> Integer
          def size = 2
          attr_reader :name #: String
        end
        class << self
          #: () -> Integer
          def self.width = 3
          class << self
            def height = 4
          end
          def pack = 5
        end
        def weight = 6
      end
    RUBY
    assert_equal %i[public unknown unknown unknown unknown public public], found.map { _1[:visibility] }
    assert_equal ["Paper::<<self#fold", "Paper::<<self#pack", "Paper#weight"], found.select { _1[:visibility] == :public }.map { _1[:key] }
    assert_equal ["() -> String"], found.fetch(2)[:types]
  end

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

  def test_constant_paths_use_names_instead_of_source_text
    ["Paper:: Sheet", "Paper::\n Sheet", "Paper:: # note\n Sheet", "::Paper:: Sheet"].each do |path|
      source = "module Paper; end\nclass #{path}\n#: () -> String\ndef fold = 'fold'\n#: () -> Integer\ndef self.pack = 1\nend"
      found = rows(source)
      assert_equal ["Paper::Sheet#fold", "Paper::Sheet::<<self#pack"], found.map { _1[:key] }
      assert_equal [:public, :public], found.map { _1[:visibility] }
    end
    assert_equal "Outer::Paper::Sheet#size", rows("module Outer; module Paper:: Sheet; def size = 1; end; end").first[:key]
    dynamic = rows("class factory::Sheet; def fold = 1; end; class Paper; def ok = 2; end")
    assert_equal [:unknown, :public], dynamic.map { _1[:visibility] }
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

  def test_attribute_types_are_parsed_before_building_method_types
    found = rows(<<~RUBY)
      class Paper
        attr_reader :kind #: String | Symbol
        attr_writer :order #: :asc | :desc | Array[:asc | :desc]
        attr_accessor :tags #: Array[String | Symbol] # :doc:
        attr_reader :both #: String & _Readable
      end
    RUBY
    assert_empty found.flat_map { _1[:invalid] }
    assert_equal ["() -> (String | Symbol)"], found[0][:types]
    order = RBS::Parser.parse_method_type(found[1][:types].first, require_eof: true).type
    assert_equal ":asc | :desc | Array[:asc | :desc]", order.return_type.to_s
    assert_equal order.return_type, order.required_positionals.fetch(0).type
    assert_equal ["() -> Array[String | Symbol]"], found[2][:types]
    assert_equal ["(Array[String | Symbol]) -> Array[String | Symbol]"], found[3][:types]
    assert_equal ["() -> (String & _Readable)"], found[4][:types]
  end

  def test_one_trailing_type_applies_to_each_literal_name
    found = rows(<<~RUBY)
      class Paper
        attr_writer :one, :two, :three #: Array[String | Symbol]
        private :two=
        class << self
          attr_accessor :size, "weight" #: Integer
        end
      end
    RUBY
    assert_equal %w[Paper#one= Paper#two= Paper#three= Paper::<<self#size Paper::<<self#size= Paper::<<self#weight Paper::<<self#weight=],
      found.map { _1[:key] }
    assert_equal %i[public private public public public public public], found.map { _1[:visibility] }
    assert_equal %i[writer writer writer reader writer reader writer], found.map { _1[:kind] }
    assert_equal [["(Array[String | Symbol]) -> Array[String | Symbol]"]], found.take(3).map { _1[:types] }.uniq
    assert found.all? { RailsInline::Snapshot.compare(_1, {}) == :attribute }
  end

  def test_attribute_comments_stay_with_their_call
    found = rows(<<~RUBY)
      class Paper
        attr_reader :first; attr_reader :last #: Integer
        attr_reader :invalid #: Array[
        attr_writer :fixed, *names #: Symbol
      end
    RUBY
    assert_equal ["Paper#last", "Paper#invalid", nil], found.map { _1[:key] }
    assert_equal ["() -> Array["], found[1][:invalid]
    assert_equal :unattached, found.last[:visibility]
    assert_equal ["Symbol"], found.last[:types]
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

  def local_calls(source, target)
    definitions = RailsInline::Source.new(source, "lib/paper.rb", local_calls: true).rows
    RailsInline.local_calls(definitions.first, RailsInline::Snapshot.index(definitions), RailsInline::Snapshot.index(rows(target)))
  end

  def test_local_calls_follow_cycles_and_stop_at_the_first_difference
    source = <<~RUBY
      class Sheet
        def size = self.width + other.height
        def width = size + scale
        def scale = factor
        def factor = 2
        def height = 3
      end
    RUBY
    assert_equal [{key: "Sheet#width", depth: 1, status: :same}, {key: "Sheet#scale", depth: 2, status: :changed}],
      local_calls(source, source.sub("scale = factor", "scale = factor + 1"))
    assert_equal [1, 2, 3], local_calls(source, source).map { _1[:depth] }
    assert_equal [1, 1, 2], local_calls(source.gsub("other.", ""), source.gsub("other.", "").sub("scale = factor", "scale = 2")).map { _1[:depth] }
  end

  def test_super_needs_the_runtime_ancestor_chain
    %w[super super() super(1)].each do |expr|
      source = "class Sheet; def size = #{expr}; end"
      assert_equal [{key: "Sheet#size", depth: 1, status: :super}], local_calls(source, source)
    end
    source = "class Sheet; def self.size = scale; def self.scale = super || super(2); end"
    assert_equal [{key: "Sheet::<<self#scale", depth: 1, status: :same},
                  {key: "Sheet::<<self#scale", depth: 2, status: :super}], local_calls(source, source)
    assert_equal [:changed], local_calls(source, source.sub("super(2)", "nil")).map { _1[:status] }
    nested = "class Sheet; def size; def helper = super; self.super; end; end"
    assert_empty local_calls(nested, nested)
  end

  def test_local_calls_separate_singletons_and_ambiguous_or_missing_helpers
    source = <<~RUBY
      class Sheet
        def self.size(unit = scale) = unit
        def self.scale = 1
        def scale = 2
      end
    RUBY
    helper = "def self.scale = 1"
    missing = source.sub(helper, "")
    duplicate = source.sub(helper, "#{helper}; #{helper}")
    assert_equal [{key: "Sheet::<<self#scale", depth: 1, status: :same}], local_calls(source, source)
    assert_equal :absent, local_calls(source, missing).first[:status]
    assert_equal :target_only, local_calls(missing, source).first[:status]
    assert_equal :ambiguous, local_calls(source, duplicate).first[:status]
    assert_equal :ambiguous, local_calls(duplicate, source).first[:status]
    assert_equal 0, local_calls(source + source, source).first[:depth]
    refute rows(source).first.key?(:sends)
  end
end
