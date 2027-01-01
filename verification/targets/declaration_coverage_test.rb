# frozen_string_literal: true

require "minitest/autorun"
require_relative "declaration_coverage"
require_relative "slots"

class DeclarationCoverageTest < Minitest::Test
  def test_sources_hold_the_folders_the_app_autoloads_from
    Dir.mktmpdir do |app|
      %w[app extras/web spec .sigfactory].each { FileUtils.mkdir_p(File.join(app, _1)) }
      %w[app/a.rb extras/web/b.rb spec/c.rb].each { File.write(File.join(app, _1), "class A; end") }
      assert_equal %w[app/a.rb], DeclarationCoverage.sources(app).keys
      patterns = %w[app/models/**/*.rb extras/**/*.rb spec/**/*.rb]
      File.write(File.join(app, ".sigfactory/facts.json"), JSON.generate(inputs: { patterns: }))
      assert_equal %w[app/a.rb extras/web/b.rb], DeclarationCoverage.sources(app).keys
    end
  end

  def inventory(text)
    Sigfactory::TypeBreakdown.new("app/one.rb" => text)
  end

  def test_shared_denominator_includes_missing_methods_and_deduplicates_writes
    data = inventory(<<~RUBY)
      module Outer
        class A
          def save(value, key:, mode: nil, &block)
            @value = value
            @value ||= key
          end
          def self.save(value)
            @other = value
          end
          def absent = nil
        end
      end
    RUBY
    default = data.measure(["class ::Outer::A\n  def save: (untyped, key: untyped, ?mode: untyped) -> untyped\nend"])
    full = data.measure([<<~RBS])
      module Outer
        class A
          @value: String?
          @other: String
          def save: (String, ?mode: untyped, key: Integer) -> bool
          def self.save: (Integer) -> untyped
          def extra: () -> bool
        end
      end
    RBS
    assert_equal({ typed: 0, interface: 0, total: 8, percentage: 0.0, void: 0, hinted: 0 }, default[:total])
    assert_equal({ typed: 5, interface: 0, total: 8, percentage: 62.5, void: 0, hinted: 0 }, full[:total])
    assert_equal 3, full[:parameters][:typed]
    assert_equal 1, full[:ivars][:total]
    assert_equal 3, full[:results][:total]
  end

  def test_a_slot_known_by_its_needs_is_counted_apart
    report = inventory("class A; def f(x, y, z); @a = x; @b = y; end; end").measure([<<~RBS])
      class A
        interface _Needs_label
          def label: (?) -> untyped
        end
        @a: _Needs_label
        @b: ::Integer
        def f: (_Needs_label, ::Integer, ::Array[_Needs_label]) -> untyped
      end
    RBS
    assert_equal [1, 2, 3], report[:parameters].values_at(:typed, :interface, :total)
    assert_equal [1, 1, 2], report[:ivars].values_at(:typed, :interface, :total)
    assert_equal [2, 3, 6], report[:total].values_at(:typed, :interface, :total)
  end

  # The overload whose block never returns is there for the body, and a call
  # fits it only where the method takes a block.
  def test_an_overload_for_the_body_alone_leaves_the_parameter_its_interface
    alone = "(untyped x, ?y: untyped) { (?) -> ::Sigfactory::for_the_body_alone } -> untyped"
    signature = "class A\n  def f: (_Needs_label x, ?y: false) -> untyped | (_Needs_title x, y: true) -> untyped | #{alone}\nend\n"
    count = ->(body) { inventory("class A; def f(x, y: false) = #{body}; end").measure([signature])[:parameters].values_at(:typed, :interface, :total) }
    assert_equal [1, 1, 2], count.call("x.label")
    assert_equal [0, 0, 2], count.call("yield(x)")
  end

  # Slots reads the same slots from the rows of results.json.
  def test_the_signatures_and_the_rows_count_the_same
    data = inventory("class Item\n  def read(x) = @x = x\nend\n")
    { "String" => [3, 0], "untyped" => [0, 0], "_Needs_title" => [0, 3], "Item::_Needs_title?" => [0, 3], ":_Needs_title" => [3, 0],
      "\"_Needs_title\"" => [3, 0], "{ _Needs_title: String }" => [3, 0], "_NeedsReview" => [3, 0] }.each do |type, expected|
      row = { "owner" => "::Item", "type" => type }
      slots = Slots.slots("methods" => [row.merge("name" => "read")], "parameters" => [row.merge("method" => "read", "parameter" => "x")], "variables" => [row.merge("name" => "@x")])
      total = data.measure(["class Item\n  @x: #{type}\n  def read: (#{type}) -> #{type}\nend\n"]).fetch(:total)

      assert_equal expected, [slots.count(&:typed), slots.count(&:interface)], type
      assert_equal expected, total.values_at(:typed, :interface), type
    end
  end

  def test_a_void_result_is_counted_apart_among_the_typed
    report = inventory("class A; def f = nil; def g = nil; def h = nil; end").measure(["class A\n  def f: () -> void\n  def g: () -> void | (Integer) -> ::Integer\n  def h: () -> untyped\nend\n"])
    assert_equal [2, 1, 3], report[:results].values_at(:typed, :void, :total)
    assert_equal [2, 1], report[:total].values_at(:typed, :void)
  end

  def test_a_result_with_one_class_among_its_overloads_counts_once
    report = inventory("class A; def f(x) = x; end").measure(["class A\n  def f: (untyped) -> _Needs_label | (untyped) -> ::Integer\nend\n"])
    assert_equal [1, 0, 1], report[:results].values_at(:typed, :interface, :total)
  end

  def test_binding_shapes_and_overloads
    data = inventory("class A; def f(x, y = 1, *args, z, k:, **opts); end; end")
    report = data.measure([<<~RBS])
      class A
        def f: (String, ?Integer, *Integer, Symbol, k: String, **Integer) -> untyped
             | (String, ?untyped, *Integer, Symbol, k: untyped, **Integer) -> Integer
      end
    RBS
    assert_equal 6, report[:parameters][:total]
    assert_equal 4, report[:parameters][:typed]
    assert_equal 1, report[:results][:typed]
    mismatched = data.measure(["class A\n  def f: (*String) -> String\nend"])
    assert_equal 0, mismatched[:parameters][:typed]
  end

  def test_reopenings_and_different_keyword_names_do_not_supply_parameter_evidence
    data = Sigfactory::TypeBreakdown.new(
      "app/a.rb" => "class A; def f(x); end; def g(a:); end; end",
      "lib/a.rb" => "class A; def f(x, y); end; end"
    )
    report = data.measure(["class A\n  def f: (Integer, Integer) -> Integer\n  def g: (b: Integer) -> Integer\nend"])
    assert_equal 3, report[:parameters][:total]
    assert_equal 0, report[:parameters][:typed]
  end

  def test_a_delegate_has_the_parameters_that_its_signature_gives
    data = inventory("class A; delegate :name, :find, to: :user; def pass(...) = user.name(...); end")
    count = ->(name, pass) { data.measure(["class A\n  def name: #{name} -> untyped\n  def find: (::Integer id) -> untyped\n  def pass: #{pass} -> untyped\nend\n"])[:parameters].values_at(:typed, :total) }
    assert_equal [1, 5], count.("(*untyped, **untyped)", "(*untyped, **untyped)")
    assert_equal [1, 3], count.("()", "(*untyped, **untyped)")
    assert_equal [1, 1], count.("()", "()")
  end

  def test_only_a_single_forwarding_parameter_takes_the_signature_slots
    data = inventory("class Shop; def ship(...) = send_out(...); end")
    count = lambda do |args|
      data.measure(["class Shop\n  def ship: #{args} -> void\nend\n"])[:parameters].values_at(:typed, :total)
    end
    assert_equal [2, 2], count.("(::Order order, by: ::String)")
    assert_equal [1, 2], count.("(::Order order, by: untyped)")
    assert_equal [0, 2], count.("(*untyped, **untyped)")
    assert_equal [0, 2], count.("(?)")
    assert_equal [0, 0], count.("()")
    assert_equal [0, 2], count.("() -> void | (?)")
    assert_equal [0, 2], data.measure(["class Shop\nend"])[:parameters].values_at(:typed, :total)

    ["def ship(*, **, &) = nil", "def ship(...) = nil; def ship(...) = nil", "def ship(order, ...) = nil",
     "def ship(order = nil, ...) = nil"].each do |source|
      data = inventory("class Shop; #{source}; end")
      assert_equal 0, count.("(::Order order, by: ::String)").first
      assert_operator count.("()").last, :>, 0
    end
  end

  def test_forwarded_parameters_in_the_held_types_plan_match_the_count
    require_relative "held_types/plan"
    files = { "app/shop.rb" => "class Shop; def ship(...) = nil; end" }
    data = HeldTypes::Places.new(files)
    Dir.mktmpdir do |dir|
      file = Pathname(dir) + "shop.rbs"
      ["(?)", "() -> void | (?)", "(?) -> void | (String)", "()", "(String, by: untyped)"].each do |args|
        sig = "class Shop\n  def ship: #{args} -> void\nend\n"
        file.write(sig)
        loader = RBS::EnvironmentLoader.new(core_root: nil)
        loader.add(path: file)
        env = RBS::Environment.from_loader(loader)
        rows = data.list(env, files, ->(_) { "derived" })["places"].select { _1["id"].start_with?("parameter ") }
        assert_equal data.measure([sig])[:parameters].values_at(:typed, :total), [rows.count { _1["kind"] == "typed" }, rows.size], args
      end
    end
  end

  def test_forwarded_keyword_without_a_type_is_listed_by_name
    data = inventory("class Shop; def self.ship(...) = send_out(...); end")
    missing = []
    data.measure(["class Shop\n  def self.ship: (::Order, by: untyped) -> void\nend"]) { |key, slot| missing << [key, slot] }
    assert_equal [["Shop.ship", ["key", "by"]]], missing
  end

  def test_unknown_is_distinct_from_zero
    data = inventory("class A; def f; end; end")
    assert_nil data.measure(["class A\nend"])[:parameters][:percentage]
    assert_match(/no generated/, data.measure([])[:reason])
    assert_match(/invalid generated/, data.measure(["class A\nend", "class"])[:reason])
    Dir.mktmpdir do |app|
      FileUtils.mkdir_p(File.join(app, "app"))
      File.write(File.join(app, "app/a.rb"), "def")
      assert_raises(ArgumentError) { DeclarationCoverage.sources(app) }
    end
  end
end
