# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/sigfactory/core/observations"

class CoreObservationsTest < Minitest::Test
  Item = Data.define(:owner, :name, :type, :singleton)
  CART = "class Cart; def add; @count = 1; end; def price; 7; end; end"

  def test_initial_nil_is_not_discarded_and_outputs_are_untouched
    variable = Item.new("::Cart", "@count", "::Integer", false)
    method = Item.new("::Cart", "price", "::Integer", false)
    rows = Sigfactory::CoreObservations.collect(
      [variable, variable.with(type: nil), variable.with(type: "untyped")], [method, method.with(singleton: true)], { "cart.rb" => CART }
    )
    assert_equal ["different spelling or type", "same", "singleton"], rows.map(&:reason)
    assert_equal ["nil | ::Integer", "::Integer", nil], rows.map(&:derived)
    assert_equal "::Integer", variable.type
    assert_includes rows[0].evidence, "initial nil and all reachable writes"
    assert_includes rows[1].evidence, "one reachable definition on Cart"
    assert_empty rows[2].evidence
    assert_empty rows[1].hypotheses
    assert_empty rows[1].sites
  end

  def test_an_unreadable_input_does_not_confirm_a_type
    item = Item.new("::Cart", "@count", "::Integer", false)
    rows = Sigfactory::CoreObservations.collect([item], [], { "broken.rb" => "class Cart;" })
    assert_equal ["no query"], rows.map(&:reason)
    assert_nil rows.first.derived
  end
  def test_deep_expression_fails_closed_without_withdrawing_the_decision
    source = "class Cart; def price; " + ("1;" * 12_000) + "end; end"
    item = Item.new("Cart", "price", "::Integer", false)
    rows = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source })
    assert_equal 1, rows.size
    assert_equal "::Integer", rows.first.existing
    if rows.first.reason == "same"
      assert_equal "::Integer", rows.first.derived
    else
      assert_equal "SystemStackError", rows.first.reason
      assert_nil rows.first.derived
    end
  end

  def test_end_marker_only_ends_its_own_source
    item = Item.new("Cart", "price", "::Integer", false)
    other = "class Cart; def price; :free; end; end"
    ["\n", "\r\n"].each do |newline|
      source = [CART, "__END__", "not ruby ("].join(newline)
      single = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source })
      assert_equal "same", single.first.reason
      both = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source, "other.rb" => other })
      assert_nil both.first.derived
      assert_equal item.type, both.first.existing
    end
  end

  def test_unicode_parent_names_do_not_block_unrelated_results
    item = Item.new("Cart", "price", "::Integer", false)
    ["Café", "::Café", "Shop::Café"].each do |parent|
      source = "#{CART}; class Café; end; module Shop; class Café; end; end; class Basket < #{parent}; end"
      [false, true].each do |enabled|
        row = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source }, line_premises: enabled).fetch(0)
        assert_equal "::Integer", row.derived
        assert_empty row.hypotheses
      end
    end
  end

  def test_nested_parent_cannot_hide_an_override_behind_a_top_level_name
    item = Item.new("Shop::Cart", "price", "::Integer", false)
    definitions = "class Cart; end; module Shop; class Cart; def price; 7; end; end; end"
    ["Cart", "::Cart", "::Shop::Cart"].each do |parent|
      child = "module Shop; class Basket < #{parent}; def price; :free; end; end; end"
      ["a.rb", "z.rb"].each do |path|
        files = { "defs.rb" => definitions, path => child }
        [false, true].each do |enabled|
          row = Sigfactory::CoreObservations.collect([], [item], files, line_premises: enabled).fetch(0)
          if parent == "::Cart"
            assert_equal "::Integer", row.derived
          else
            assert_nil row.derived
          end
        end
      end
    end
  end

  def test_reopening_a_subclass_does_not_hide_an_override
    item = Item.new("Cart", "price", "::Integer", false)
    ["Cart", "::Cart", "(Cart)", ":: Cart", "choose_parent", "choose_parent::Cart"].each do |parent|
      child = "class Basket < #{parent}; def price; :free; end; end"
      ["a.rb", "z.rb"].each do |position|
        sources = { "base.rb" => CART, "child.rb" => child, position => "class Basket; end" }
        row = Sigfactory::CoreObservations.collect([], [item], sources).fetch(0)
        assert_nil row.derived, sources.inspect
        assert_equal "::Integer", row.existing
      end
    end
  end

  def test_interpolation_retains_writes_even_with_a_conversion_premise
    variable = Item.new("Cart", "@count", "nil | ::Integer", false)
    ['"#{@count = :bad}"', ':"#{@count = :bad}"', '/#{@count = :bad}/'].each do |literal|
      files = { "cart.rb" => "class Cart; def add; @count = 1;\n#{literal}; @count; end; end" }
      ordinary = Sigfactory::CoreObservations.collect([variable], [], files).first
      assert_nil ordinary.derived
      conditional = Sigfactory::CoreObservations.collect([variable], [], files, line_premises: true).first
      assert_equal "nil | ::Integer | ::Symbol", conditional.derived
      assert_includes conditional.hypotheses, "H_line_preserves_types:cart.rb:2"
    end
  end

  def test_a_write_only_translation_cannot_supply_the_stored_value
    variable = Item.new("Cart", "@count", "nil | ::Integer", false)
    expressions = ["false && 1", "true || 1", "case 1; when 1; :ok; else 2; end",
                   "begin; :ok; ensure; 2; end", "begin; :ok; rescue; 2; end", "-> { 1 }", "defined?(1)"]
    expressions.each do |expression|
      ["@count", "self.count"].each do |target|
        files = { "cart.rb" => "class Cart; attr_writer :count; def add; #{target} = (#{expression}); end; end" }
        row = Sigfactory::CoreObservations.collect([variable], [], files, line_premises: true).first
        assert_nil row.derived, [target, expression].inspect
      end
    end
    files = { "cart.rb" => "class Cart; def add; @count += 1; end; end" }
    assert_nil Sigfactory::CoreObservations.collect([variable], [], files).first.derived
  end

  def test_optional_parameters_can_write_before_the_body
    variable = Item.new("Cart", "@count", "nil | ::Integer", false)
    method = Item.new("Cart", "price", "::Integer", false)
    ["n = (@count = :bad)", "n: (@count = :bad)", "n = 0, k: (@count = :bad)"].each do |params|
      source = "class Cart; def initialize; @count = 1; end; def price(#{params}); 7; end; end"
      rows = Sigfactory::CoreObservations.collect([variable], [method], { "cart.rb" => source })
      assert_equal ["nil | ::Integer | ::Symbol", "::Integer"], rows.map(&:derived)
    end
  end

  def test_read_after_direct_assignment_does_not_apply_to_a_writer_call
    variable = Item.new("Cart", "@x", "nil | ::Symbol | ::Integer", false)
    method = Item.new("Cart", "read", "::Integer", false)
    prelude = "class Cart; attr_writer :x; def x=(n); @x = :other; end;"
    ["@x", "self.x"].each do |target|
      source = "#{prelude} def read; #{target} = 1; @x; end; end"
      field, result = Sigfactory::CoreObservations.collect([variable], [method], { "cart.rb" => source })
      assert_equal variable.type, field.derived
      assert_equal(target == "@x" ? method.type : variable.type, result.derived)
    end
  end

  def test_equivalent_union_members_do_not_inflate_exact_matches
    item = Item.new("Cart", "@count", "::Integer?", false)
    row = Sigfactory::CoreObservations.collect([item], [], { "cart.rb" => CART }).first
    assert_equal "different spelling or type", row.reason
    assert_includes row.evidence, "same union members"
    assert_equal "::Integer?", row.existing
    assert_equal "nil | ::Integer", row.derived
    ["::Integer", "Integer?", "untyped", "void", "nil | ::String", "(", "::Array[::Integer]?"].each do |text|
      refute Sigfactory::CoreObservations.same_arms?(text, row.derived), text
    end
    assert Sigfactory::CoreObservations.same_arms?("::String | bool | nil", "bool? | ::String | bool")
    refute Sigfactory::CoreObservations.same_arms?("::Array[::Integer]?", "nil | ::Array[::Integer]")
  end

  def test_skipped_writer_and_dynamic_namespace_do_not_prove_a_literal_result
    field = Item.new("Cart", "@x", "::Integer", false)
    method = Item.new("Cart", "read", "::Integer", false)
    ["@x = (obj&.x = 1)", "@x = (obj&.x = 1); @x", "obj&.x = 1.5", "obj&.x = /x/",
     "@x = 1.5; (@x = Cart)::N; @x", "@x = 1; (@x = Cart)::N; @x"].each do |body|
      source = "class Cart; N = 0; attr_writer :x; def read(obj = nil); #{body}; end; end"
      variable, result = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source })
      assert_nil result.derived, body
      assert_nil variable.derived, body if body.include?("@x =")
    end
  end

  def test_rescue_and_multiple_assignment_keep_every_possible_write
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    ["begin; Missing; rescue (@x = :bad; NameError); end",
     "begin; Missing; rescue NameError => @x; end",
     "begin; Missing; rescue NameError => self.x; end",
     "self.x, y = :bad, 1", "y, self.x = 1, :bad", "y, *self.x = 1, :bad",
     "other = self; other.x, y = :bad, 1"].each do |body|
      source = "class Cart; attr_writer :x; def read; @x = 1.5; #{body}; @x; end; end"
      row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }).first
      refute_equal field.type, row.derived, body
    end
  end

  def test_an_aliased_writer_blocks_only_the_affected_field
    fields = %w[@x @other].map { |name| Item.new("Cart", name, "nil | ::Float", false) }
    [["alias y= x=", "self.y = :bad"], ["alias_method :y=, :x=", "self.y = :bad"],
     ["alias store x=; alias save store", "save(:bad)"]].each do |declaration, call|
      source = <<~SOURCE
        class Cart
          attr_writer :x
          #{declaration}
          def read
            @other = 1.5
            @x = 1.5
            #{call}
            @x
          end
        end
      SOURCE
      target, other = Sigfactory::CoreObservations.collect(fields, [], { "cart.rb" => source })
      assert_nil target.derived, declaration
      assert_equal fields.last.type, other.derived, declaration
    end
  end

  def test_singleton_definitions_keep_effects_on_instances
    variable = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", variable.type, false)
    ["c.x = :bad", "c.x, = [:bad]", "c.instance_variable_set(:@x, :bad)",
     "alias_method :save, :x=; c.save(:bad)", "@x = :class_only"].each do |body|
      source = <<~SOURCE
        class Cart
          attr_writer :x
          class << self
            def put(c)
              #{body}
            end
          end
          def read
            @x = 1.5
            Cart.put(self)
            @x
          end
        end
      SOURCE
      field, result = Sigfactory::CoreObservations.collect([variable], [method], { "cart.rb" => source })
      if body == "@x = :class_only"
        assert_equal variable.type, field.derived
      else
        refute_equal variable.type, field.derived, body
        refute_equal variable.type, result.derived, body
      end
    end
  end

  def test_indirect_dispatch_never_hides_a_write
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    ["[self, :bad].reduce(:x=)", "[self, :bad].inject('x=')", "[:bad].reduce(self, :x=) { 1 }",
     "[self].each_with_object(:bad, &:x=)", "writer = :x=; [self, :bad].reduce(&writer)",
     "writer = :x=; [self].each_with_object(:bad, &writer)"].each do |body|
      source = "class Cart; attr_writer :x; def read; @x = 1.5; #{body}; @x; end; end"
      row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }).first
      assert_nil row.derived, body
    end
    ["def self.setup; def put; @x = :bad; end; end",
     "class << self; def setup; def put; @x = :bad; end; end; end"].each do |setup|
      source = "class Cart; #{setup}; setup; def read; @x = 1.5; put; @x; end; end"
      row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }).first
      assert_nil row.derived, setup
    end
    source = "class Cart; def read; @x = 1.5; [1].map(&:to_s); [1].reduce(0) { |a,b| a+b }; @x; end; end"
    row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }).first
    assert_equal field.type, row.derived
  end

  def test_an_alias_of_a_dispatch_method_and_a_writer_super_call_are_opaque
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    sources = %w[send __send__ public_send].map do |dispatch|
      "class Cart; attr_writer :x; alias put #{dispatch}; def read; @x = 1.5; put(:x=, :bad); @x; end; end"
    end
    sources << "class Cart; alias_method :put, :instance_variable_set; def read; @x = 1.5; put(:@x, :bad); @x; end; end"
    sources << "class Box; attr_writer :x; end; class Cart < Box; def x=(v); super(:bad); end; def read; @x = 1.5; self.x = 2.5; @x; end; end"
    sources.each do |source|
      row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }).first
      assert_nil row.derived, source
    end
  end

  def test_unrelated_definitions_do_not_hide_reflective_calls
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    ["method(:x=)[:bad]", "public_method(:x=)[:bad]", ":x=.to_proc[self, :bad]",
     "method(:send)[:x=, :bad]", "method(:instance_variable_set)[:@x, :bad]"].each do |call|
      source = <<~SOURCE
        class Other
          def method; end
          def public_method; end
          def to_proc; end
        end
        class Cart
          attr_writer :x
          def read
            @x = 1.5
            #{call}
            @x
          end
        end
      SOURCE
      [[], ["H_lib_ivar_frame"]].each do |hypotheses|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, hypotheses:)
        rows.each { |row| assert_nil row.derived, call }
      end
    end
  end

  def test_generated_writer_in_a_helper_may_belong_to_a_different_class
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    ["attr_writer :x", "attr_accessor :x", 'self.attr_writer "x"', "[1].each { attr_writer :x }"].each do |declaration|
      source = <<~SOURCE
        module Tools
          def install
            #{declaration}
          end
        end
        class Cart
          extend Tools
          install
          def read
            @x = 1.5
            Cart.new.put(self)
            @x
          end
          def put(c)
            c.x = :bad
          end
        end
      SOURCE
      rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source })
      rows.each { |row| assert_nil row.derived, declaration }
    end
  end

  def test_a_relative_qualified_reopening_can_target_an_outer_constant
    variable = Item.new("Outer::Cart", "@x", "nil | ::Float", false)
    method = Item.new("Outer::Cart", "read", variable.type, false)
    ["class", "module"].each do |kind|
      source = <<~SOURCE
        module Outer
          #{kind} Cart
            def read
              @x = 1.5
              put
              @x
            end
          end
        end
        module A
          #{kind} Outer::Cart
            def put
              @x = :bad
            end
          end
        end
      SOURCE
      [true, false].each do |line_premises|
        rows = Sigfactory::CoreObservations.collect([variable], [method], { "cart.rb" => source }, line_premises:)
        rows.each { |row| assert_nil row.derived, kind }
        program = Sigfactory::Semantics::Translator.new.translate(source)
        assert_includes program.havocs.map(&:reason), "unresolved_namespace"
      end
    end
  end

  def test_mixin_and_parent_references_can_resolve_outside_the_top_level
    field = Item.new("Outer::Cart", "@x", "nil | ::Float", false)
    method = Item.new("Outer::Cart", "read", field.type, false)
    sources = %w[include prepend].map do |op|
      "module Mix; end; module Outer; module Mix; def put; @x = :bad; end; end; class Cart; #{op} Mix"
    end
    sources << "class Base; end; class Top; class Base; def put; @x = :bad; end; end; end; class Outer < Top; class Cart < Base"
    sources << "class Base; end; module Top; class Base; def put; @x = :bad; end; end; end; class Outer; include Top; class Cart < Base"
    sources.each do |prefix|
      source = "#{prefix}; def read; @x = 1.5; put; @x; end; end; end"
      [true, false].each do |line_premises|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, line_premises:)
        rows.each { |row| assert_nil row.derived, prefix }
      end
    end
    absolute = "#{sources.first.sub('include Mix', 'include ::Outer::Mix')}; end; end"
    assert_empty Sigfactory::Semantics::Translator.new.translate(absolute).havocs
  end

  def test_instance_extension_and_reopening_below_an_alias_do_not_lose_writes
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    mixin = "module Mix; def put; @x = :bad; end; end"
    sources = ["extend Mix", "self.extend Mix"].map do |call|
      "#{mixin}; class Cart; def read; @x = 1.5; #{call}; put; @x; end; end"
    end
    ["def put; @x = :bad; end", "include Mix"].each do |body|
      sources << <<~SOURCE
        #{mixin}
        module Outer; module Sub; end; end
        Alt = Outer
        module Alt::Sub; #{body}; end
        class Cart; include ::Outer::Sub; def read; @x = 1.5; put; @x; end; end
      SOURCE
    end
    sources.each do |source|
      [true, false].each do |line_premises|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, line_premises:)
        rows.each { |row| assert_nil row.derived, source }
      end
    end
  end

  def test_indirect_mixin_dispatch_and_computed_class_aliases
    mixin = "module Mix; def put; @x = :bad; end; end"
    sources = ["alias add extend", "alias_method :add, :extend"].map do |decl|
      "#{mixin}; class Cart; #{decl}; def read; @x = 1.5; add Mix; put; @x; end; end"
    end
    %w[include prepend].each do |operation|
      sources << "#{mixin}; class Cart; class << self; alias add #{operation}; end; add Mix; def read; @x = 1.5; put; @x; end; end"
    end
    ["(Cart)", "true ? Cart : nil", "begin; Cart; end", "Cart || nil"].each do |rhs|
      sources << "class Cart; def read; @x = 1.5; put; @x; end; end; Alt = #{rhs}; class Alt; def put; @x = :bad; end; end"
    end
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    sources.each do |source|
      rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source })
      rows.each { |row| assert_nil row.derived, source }
    end
  end

  def test_object_qualified_reopenings_share_the_top_level_method_table
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    body = "def put; @x = :bad; end"
    ["class Object::Cart; #{body}; end", "class ::Object::Object::Cart; #{body}; end",
     "class Object; class Cart; #{body}; end; end", "class ::Object; class Cart; #{body}; end; end"].each do |extra|
      source = "class Cart; def read; @x = 1.5; put; @x; end; end; #{extra}"
      [true, false].each do |line_premises|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, line_premises:)
        rows.each { |row| assert_nil row.derived, extra }
      end
    end
  end

  def test_a_direct_definition_may_be_replaced_by_a_conditional_def_or_reader
    method = Item.new("Cart", "read", "::Float", false)
    sources = ["if true; def read; :bad; end; end", "[1].each { def read; :bad; end }",
               "attr_reader ('re' + 'ad')", "self.attr_accessor ('re' + 'ad')"].map do |body|
      "class Cart; def initialize; @read = :bad; end; def read; 1.5; end; #{body}; end"
    end
    sources << "class Cart; def initialize; @read = :bad; end; def read; 1.5; end; end; Cart.attr_reader :read"
    sources.each do |source|
      [true, false].each do |line_premises|
        row = Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => source }, line_premises:).first
        assert_nil row.derived, source
      end
    end
  end

  def test_an_alias_installed_by_an_extended_helper_can_replace_the_result
    method = Item.new("Cart", "read", "::Float", false)
    ["alias_method :read, :bad", "self.alias_method :read, :bad",
     "alias_method :copy, :bad; alias_method :read, :copy"].each do |setup|
      source = <<~SOURCE
        module Helper
          def setup
            #{setup}
          end
        end
        class Cart
          def read; 1.5; end
          def bad; :bad; end
          extend Helper
          setup
        end
      SOURCE
      [true, false].each do |line_premises|
        row = Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => source }, line_premises:).first
        assert_nil row.derived, setup
      end
    end
  end

  def test_a_later_declaration_can_hide_an_inherited_constant
    variable = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", variable.type, false)
    ["class Cart < Sub::Base", "class Cart < ::Sub::Base", "Alt = Sub::Base; class Cart < Alt",
     "class Cart; include Sub::Base", "class Cart; prepend Sub::Base"].each do |header|
      kind = header.include?(" < ") ? "class" : "module"
      source = <<~SOURCE
        class Top; #{kind} Base; def put; @x = :bad; end; end; end
        class Sub < Top; end
        #{header}
          def read; @x = 1.5; put; @x; end
        end
        #{kind} Sub::Base; end
      SOURCE
      rows = Sigfactory::CoreObservations.collect([variable], [method], { "cart.rb" => source }, line_premises: true)
      rows.each { |row| assert_nil row.derived, header }
    end
  end

  def test_super_can_forward_an_indirect_writer_as_a_block
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    [":x=", "writer", ":public_send", ":instance_variable_set"].each do |block|
      args = { ":public_send" => ":x=, ", ":instance_variable_set" => ":@x, " }.fetch(block, "")
      source = <<~SOURCE
        class Box
          def put; yield self, #{args}:bad; end
        end
        class Cart < Box
          attr_writer :x
          def put; writer = :x=; super(&#{block}); end
          def read; @x = 1.5; put; @x; end
        end
      SOURCE
      rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source })
      rows.each { |row| assert_nil row.derived, block }
    end
  end

  def test_an_overridden_declaration_can_yield_to_a_writer
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    %w[include prepend].each do |op|
      source = <<~SOURCE
        module Mix; end
        class Cart
          def self.#{op}(mod); yield; end
          def read
            @x = 1.5
            Cart.#{op}(Mix) { @x = :bad }
            @x
          end
        end
      SOURCE
      row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }).first
      assert_nil row.derived, op
    end
  end

  def test_a_single_splat_can_dispatch_a_writer_even_under_a_library_frame
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    hypotheses = ["H_lib_ivar_frame"]
    %w[send public_send __send__].product([":x=, :bad", ":instance_variable_set, :@x, :bad"]).each do |dispatch, args|
      source = "class Cart; attr_writer :x; def read; @x = 1.5; #{dispatch}(*[#{args}]); @x; end; end"
      row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }, hypotheses:).first
      assert_nil row.derived, source
    end
    source = "class Cart; attr_writer :x; def forward(...); send(...); end; def read; @x = 1.5; forward(:x=, :bad); @x; end; end"
    row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }, hypotheses:).first
    assert_nil row.derived
    source = "class Cart; def read(m); @x = 1.5; send(m); @x; end; end"
    row = Sigfactory::CoreObservations.collect([field], [], { "cart.rb" => source }, hypotheses:).first
    assert_equal field.type, row.derived
  end

  def test_a_return_in_a_parameter_default_can_skip_the_body
    method = Item.new("Cart", "read", "::Float", false)
    ["arg =", "arg:"].each do |param|
      ["return :bad", ":unused"].each do |body|
        source = "class Cart; def put; yield; end; def read(#{param} put { #{body} }); 1.5; end; end"
        row = Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => source }).first
        if body.start_with?("return")
          assert_nil row.derived, source
        else
          assert_equal method.type, row.derived
        end
      end
    end
  end

  def test_enumerator_creation_can_defer_dispatch_to_a_writer
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    %w[to_enum enum_for].product(["(:x=, :bad).to_a", "(:x=).each(:bad) {}"]).each do |operation, args|
      source = <<~SOURCE
        class Other
          def #{operation}; end
          def to_a; end
        end
        class Cart
          attr_writer :x
          def read
            @x = 1.5
            #{operation}#{args}
            @x
          end
        end
      SOURCE
      [[], ["H_lib_ivar_frame"]].each do |hypotheses|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, hypotheses:)
        rows.each { |row| assert_nil row.derived, source }
      end
    end
  end

  def test_a_constant_hook_can_supply_an_unrelated_parent_before_a_declaration
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    ["def self.const_missing(name); Box; end",
     "class << self; def fallback(name); Box; end; alias const_missing fallback; end"].each do |hook|
      ["class", "module"].each do |kind|
        header = kind == "class" ? "< Outer::Missing" : "; include Outer::Missing"
        source = <<~SOURCE
          #{kind} Box; def put; @x = :bad; end; end
          module Outer; #{hook}; end
          class Cart #{header}
            def read; @x = 1.5; put; @x; end
          end
          #{kind} Outer::Missing; end
        SOURCE
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, line_premises: true)
        rows.each { |row| assert_nil row.derived, hook }
      end
    end
  end

  def test_a_dead_alias_cannot_explain_an_earlier_computed_parent
    field = Item.new("Cart", "@x", "nil | ::Float", false)
    method = Item.new("Cart", "read", field.type, false)
    ["class Cart < Alt", "Parent = Alt; class Cart < Parent", "class Cart; include Alt", "class Cart; prepend Alt"].each do |header|
      kind = header.include?(" < ") ? "class" : "module"
      source = <<~SOURCE
        #{kind} Base; def put; @x = :bad; end; end
        Alt = (Base)
        #{header}
          def read; @x = 1.5; put; @x; end
        end
        #{kind} Good; end
        Alt = Good if false
      SOURCE
      rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, line_premises: true)
      rows.each { |row| assert_nil row.derived, header }
    end
  end

  def test_class_objects_can_call_methods_inherited_from_module_or_object
    %w[BasicObject Object Module Class].each do |owner|
      field = Item.new(owner, "@x", "nil | ::Float", false)
      method = Item.new(owner, "read", field.type, false)
      source = <<~SOURCE
        class #{owner}; def read; @x = 1.5; put; @x; end; end
        class Cart; def self.put; @x = :bad; end; end
      SOURCE
      [[], ["H_lib_ivar_frame"]].each do |hypotheses|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, hypotheses:, line_premises: true)
        assert_equal 2, rows.size
        rows.each { |row| assert_nil row.derived, owner }
      end
    end
  end

  def test_preloaded_superclasses_and_factory_subclasses_are_not_closed
    read = "def read; @x = 1.5; put; @x; end"
    write = "def put; @x = :bad; end"
    cases = {
      "class Exception; #{write}; end; class StandardError; #{read}; end" => "StandardError",
      "class StandardError; #{write}; end; class RuntimeError; #{read}; end" => "RuntimeError",
      "class IO; #{write}; end; class File; #{read}; end" => "File",
      "class Cart; #{read}; end; class Builder; CHILD = Class.new(Cart) { #{write} }; end" => "Cart",
      "class Cart; def read; 1.5; end; end; CHILD = Class.new(Cart) { |k,t=(def read; :bad; end)| }" => "Cart",
      "class Cart; def read; 1.5; end; end; fn = ->(k,t=(def read; :bad; end)) {}; CHILD = Class.new(Cart, &fn)" => "Cart",
      "class Cart; def read; @x = 1; end; end; CHILD = Class.new(Cart) { def read; :bad; end }" => "Cart"
    }
    cases.each do |source, owner|
      field = Item.new(owner, "@x", "nil | ::Float", false)
      method = Item.new(owner, "read", field.type, false)
      [[], ["H_lib_ivar_frame"]].each do |hypotheses|
        rows = Sigfactory::CoreObservations.collect([field], [method], { "cart.rb" => source }, hypotheses:, line_premises: true)
        assert_equal 2, rows.size
        rows.each { |row| assert_nil row.derived, source }
      end
    end
  end

  def test_generated_setter_can_override_an_explicit_method
    method = Item.new("Cart", "x=", "::Float", false)
    ["attr_writer :x", "attr_accessor 'x'", "self.attr_writer :y, :x"].each do |writer|
      ["class Cart; def x=(v); 1.5; end; #{writer}; end",
       "class Cart; def x=(v); 1.5; end; end; class Child < Cart; #{writer}; end",
       "module M; #{writer}; end; class Cart; prepend M; def x=(v); 1.5; end; end"].each do |source|
        row = Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => source }).fetch(0)
        assert_nil row.derived, source
      end
    end
    safe = "class Cart; def x=(v); 1.5; end; attr_writer :y; end"
    assert_equal "::Float", Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => safe }).fetch(0).derived
  end

  def test_mixin_dispatch_uses_the_canonical_host_and_target
    method = Item.new("Cart", "x=", "::Float", false)
    source = <<~SOURCE
      module Mix; attr_writer :x; end
      class Cart; def x=(v); 1.5; end; end
      Alt = Cart
      Writers = Mix
    SOURCE
    ["Alt.prepend Mix", "Cart.prepend Writers", "Alt.prepend Writers",
     "class Child < Cart; end; Sub = Child; Sub.include Writers"].each do |edge|
      row = Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => source + edge }).fetch(0)
      assert_nil row.derived, edge
    end
    safe = source + "Alt.include Writers"
    assert_equal "::Float", Sigfactory::CoreObservations.collect([], [method], { "cart.rb" => safe }).fetch(0).derived
  end
end
