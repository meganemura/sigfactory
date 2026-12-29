# frozen_string_literal: true

require "test_helper"
require "json"
require "tmpdir"

# `assumed --leaks`: what a type written by hand still takes for granted, with
# every other written type held to be true (Leaks).
class LeaksTest < Minitest::Test
  STEEPFILE = "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n"
  GEMSPEC = <<~RUBY
    Gem::Specification.new do |spec|
      spec.name = "desk"
      spec.version = "0.1.0"
      spec.summary = "An invented gem"
      spec.authors = ["Nobody"]
      spec.files = Dir["lib/**/*.rb"]
    end
  RUBY
  INFERRING = "Sigfactory.infer_types = true\n"

  def test_a_wider_variable_points_to_each_conflicting_write_including_a_default
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def initialize = @tone = "red"
        def fill(x = (@tone = 1)) = x
        def reset = @tone = 2
      end
      class Shelf
        def fill = @tone = 3
      end
    RUBY
      class Desk
        @tone: String
      end
    RBS
    assert_equal 0, status, err
    assert_equal %w[lib/desk.rb:3 lib/desk.rb:4], found.select { _1[1] == "other" }.map { _1[2] }.sort, found.inspect
    assert found.any? { |_, kind, at, why| kind == "unread" && at.nil? && why.include?("other classes or modules") }
  end

  def test_a_local_write_does_not_explain_away_a_module_writing_the_same_type
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      module Toned
        def paint = @tone = 4
      end
      class Desk
        include Toned
        def initialize = @tone = "red"
        def fill = @tone = 1
      end
    RUBY
      class Desk
        @tone: String
      end
    RBS
    assert_equal 0, status, err
    assert found.any? { |_, kind, at, _| kind == "other" && at == "lib/desk.rb:7" }, found.inspect
    assert found.any? { |_, kind, at, why| kind == "unread" && at.nil? && why.include?("other classes or modules") }, found.inspect
  end

  # The leaks of an invented gem as [subject, kind, place, what], with what
  # the command printed beside them.
  def leaks(ruby, rbs, config: INFERRING)
    Dir.mktmpdir do |dir|
      { "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "sig/hand/desk.rbs" => rbs, "Steepfile" => STEEPFILE, "config/sigfactory.rb" => config }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      yield dir if block_given?
      status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json")
      written = Dir[File.join(dir, "sig/sigfactory/**/*.rbs")].to_h { [_1, File.binread(_1)] }
      [status, out.lines.map { JSON.parse(_1).values_at("subject", "kind", "at", "what") }, err, written]
    end
  end

  def test_the_storage_and_reader_point_at_the_matching_automatic_writer
    ruby = <<~RUBY
      class Other
        attr_writer :label
      end
      class Desk
        # attr_accessor :label
        attr_accessor :label
        def initialize
          @label = "hello"
        end
        class << self
          attr_writer :label
        end
      end
    RUBY
    rbs = "class Desk\n  @label: String\n  def label: () -> String\n  def label=: (untyped) -> untyped\nend\n"
    status, rows, err, = leaks(ruby, rbs)
    assert_equal 0, status, err
    warnings = rows.select { _1.last.include?("an attribute writer on ::Desk") }
    assert_equal ["@label of Desk", "the result of Desk#label"], warnings.map(&:first).sort
    assert_equal ["lib/desk.rb:6"], warnings.map { _1[2] }.uniq
    assert rows.any? { _1[1] == "unread" }
  end

  def test_an_absolute_declaration_does_not_borrow_the_nested_methods_result
    ruby = "class Desk\n  def name = unknown\nend\nmodule Outer\n  class Desk\n    def name = 'ok'\n  end\nend\n"
    rbs = "module Outer\n  class ::Desk\n    def name: () -> String\n  end\nend\n"
    status, rows, err, = leaks(ruby, rbs)
    assert_equal 0, status, err
    assert_equal [["the result of Desk#name", "result", "lib/desk.rb:2"]], rows.map { _1.first(3) }

    status, rows, err, = leaks(ruby, rbs.sub("::Desk", "Desk"))
    assert_equal 0, status, err
    assert_empty rows
  end

  def test_a_stopped_checker_can_hide_the_call_site
    ruby = "class Desk\n  def label(n) = n\nend\n"
    rbs = "class Desk\n  def label: (String n) -> String\nend\n"
    ["", "def missing(\n"].each do |tail|
      status, rows, err, = leaks(ruby, rbs) do |dir|
        File.write(File.join(dir, "lib/use.rb"), "Desk.new.label(1)\n#{tail}")
      end
      assert_equal 0, status, err
      refute_empty rows
      if tail.empty?
        assert_includes rows.map { _1[2] }, "lib/use.rb:1"
        refute_includes err, "Incomplete leak report"
      else
        assert_includes err, "Incomplete leak report"
        assert_includes err, "Unchecked: lib/use.rb"
        refute_includes err, "Unchecked: lib/desk.rb"
      end
    end
  end

  def test_a_shared_declaration_keeps_each_methods_return_site
    rbs = "class Desk\n  def self?.label: () -> String\nend\n"
    [["unknown", "'ok'", "Desk.label", 2], ["'ok'", "unknown", "Desk#label", 3]].each do |own, instance, method, line|
      ruby = "class Desk\n  def self.label = #{own}\n  def label = #{instance}\nend\n"
      status, rows, err, = leaks(ruby, rbs)
      assert_equal 0, status, err
      assert_equal [["the result of #{method}", "lib/desk.rb:#{line}"]], rows.map { _1.values_at(0, 2) }.uniq
    end
  end

  def test_a_shared_declaration_keeps_a_class_call_with_the_class_method
    ["", ":"].each do |suffix|
      ruby = "class Desk\n  def self.label(item#{suffix}) = 'ok'\n  def label(item#{suffix}) = 'ok'\nend\nDesk.label(#{suffix.empty? ? 'unknown' : 'item: unknown'})\n"
      rbs = "class Desk\n  def self?.label: (#{suffix.empty? ? 'String item' : 'item: String'}) -> String\nend\n"
      status, rows, err, = leaks(ruby, rbs)
      assert_equal 0, status, err
      assert_equal ["item of Desk.label"], rows.select { _1[2] == "lib/desk.rb:5" }.map(&:first).uniq
    end
  end

  def test_a_shared_declaration_does_not_supply_a_missing_class_method_body
    status, rows, err, = leaks("class Desk\n  def label = unknown\nend\n", "class Desk\n  def self?.label: () -> String\nend\n")
    assert_equal 0, status, err
    assert_equal ["the result of Desk#label"], rows.select { _1[2] == "lib/desk.rb:2" }.map(&:first).uniq
  end

  def test_a_shared_declaration_keeps_the_call_of_a_module_method_with_one_body
    ["module_function", "extend self"].each do |exposure|
      status, rows, err, = leaks(<<~RUBY, "module Desk\n  def self?.label: (String x) -> String\nend\n")
        require "json"
        module Desk
          #{exposure}
          def label(x) = x.to_s
        end
        Desk.label(JSON.parse("1"))
      RUBY
      assert_equal 0, status, err
      assert_includes rows.map { _1.take(3) }, ["x of Desk.label", "argument", "lib/desk.rb:6"]
    end
  end

  def test_a_shared_declaration_keeps_calls_without_an_exact_receiver
    status, rows, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        def self.label(x) = x.to_s
        def label(x) = x.to_s
        def self.go = label(JSON.parse("1"))
        def self.run = self.label(JSON.parse("1"))
      end
      class Sub < Desk; end
      Sub.label(JSON.parse("1"))
      [Desk, Sub].each { |k| k.label(JSON.parse("1")) }
    RUBY
      class Desk
        def self?.label: (String x) -> String
      end
      class Sub < Desk
      end
    RBS
    assert_equal 0, status, err
    %w[Desk.label Desk#label].each do |method|
      sites = rows.select { _1.first == "x of #{method}" }.filter_map { _1[2] }
      assert_equal [5, 6, 9, 10].map { "lib/desk.rb:#{_1}" }.sort, sites.uniq.sort
    end
  end

  def test_a_class_object_write_is_not_an_absent_write
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def self.title
          @title ||= "example"
        end
      end
    RUBY
      class Desk
        self.@title: String?
      end
    RBS
    assert_equal 0, status, err
    assert found.any? { |_, kind, place, why| kind == "unread" && place == "lib/desk.rb:3" && why.include?("class object") }, found.inspect
    refute found.any? { _1.last.include?("no write") }
  end

  def test_a_receiver_check_belongs_to_the_method_that_makes_it
    status, rows, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        def read; x = JSON.parse('1'); raise unless x.is_a?(String); x; end; def next_item; 'ok'; end
      end
    RUBY
      class Desk
        def read: () -> String
        def next_item: () -> String
      end
    RBS
    assert_equal 0, status, err
    checks = rows.select { _1.last.include?("receiver can override") }
    assert_equal [["the result of Desk#read", "lib/desk.rb:3"]], checks.map { _1.values_at(0, 2) }
  end

  def test_a_shadowed_constant_can_narrow_a_case_or_a_multiline_argument
    ["Desk::String, rest = Integer, 2", "Desk.public_send(:const_set, :String, Integer)"].each do |replacement|
      status, found, err, = leaks(<<~RUBY, <<~RBS)
        require "json"
        class Desk
          def run(text)
            value = JSON.parse(text)
            store(
              if String === value then value else "x" end
            )
            case value
            when String then value
            else "x"
            end
          end
          private def store(value) = @saved = value
        end
        #{replacement}
      RUBY
        class Desk
          def run: (::String text) -> ::String
          private def store: (::String value) -> void
        end
      RBS
      assert_equal 0, status, err
      assert found.any? { _1.first == "value of Desk#store" && _1[2] == "lib/desk.rb:6" }, found.inspect
      assert found.any? { _1.first == "the result of Desk#run" && _1[2] == "lib/desk.rb:9" }, found.inspect
    end
  end

  def test_entry_checks_need_known_parents_even_outside_the_checked_directory
    source = "class Desk\n  def initialize(item)\n    raise unless String === item\n    @item = item\n  end\nend\n"
    signature = "class Desk\n  def initialize: (String item) -> void\nend\n"
    other = "def initialize(item) = @item = item"
    [
      "Base = Desk; class Small < Base; #{other}; end",
      "Small = Class.new(Desk); class Small; #{other}; end",
      "def base = Desk; class Small < base; #{other}; end"
    ].each do |extra|
      status, rows, err, = leaks(source + extra, signature)
      assert_equal 0, status, err
      assert_includes rows.map(&:first), "item of Desk#initialize", extra
    end
    status, rows, err, = leaks(source, signature) do |dir|
      File.write(File.join(dir, "Rakefile"), "class Desk; #{other}; end")
    end
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "item of Desk#initialize"

    assert rows.any? { _1.last.include?("check at lib/desk.rb:3") && _1.last.include?("Rakefile:1") }, rows.inspect

    status, rows, err, = leaks(source + "class Table; #{other}; end", signature)
    assert_equal 0, status, err
    refute_includes rows.map(&:first), "item of Desk#initialize"
    assert_includes err, "1 parameter checked at entry"
  end

  def test_a_reopened_class_can_have_a_parent_from_evaluated_text
    source = "class Desk\n  def take(item)\n    raise unless String === item\n    item\n  end\nend\n"
    signature = "class Desk\n  def take: (String item) -> void\nend\n"
    ["Small = Class.new(Desk)", "class Small < Desk; end"].each do |code|
      status, rows, err, = leaks(source + "eval(#{code.inspect})\nclass Small; def take(item) = item; end", signature)
      assert_equal 0, status, err
      assert_includes rows.map(&:first), "item of Desk#take"
    end
  end

  def test_guard_advice_and_entry_checks_follow_the_written_namespace
    source = <<~RUBY
      class Card; end
      module Shop
        class Card; end
        class Desk
          def take(item)
            raise unless Card === item
            item
          end
        end
      end
    RUBY
    signature = "class Card\nend\nmodule Shop\n  class Desk\n    def take: (Card item) -> untyped\n  end\nend\n"
    ["Card", "::Card"].each do |guard|
      status, rows, err, = leaks(source.sub("Card ===", "#{guard} ==="), signature) do |dir|
        File.write(File.join(dir, "sig/hand/card.rbs"), "module Shop\n  class Card\n  end\nend\n")
      end
      assert_equal 0, status, err
      items = rows.select { _1.first == "item of Shop::Desk#take" }
      refute_empty items
      refute items.any? { _1.last.include?("Use `::Card ===") }
      assert items.any? { _1.last.include?("resolves to `::Shop::Card`") } if guard == "Card"
    end

    own = "class Desk\n  class Card; end\n  def take(item)\n    raise unless Card === item\n    item\n  end\nend\n"
    status, rows, err, = leaks(own, "class Desk\n  class Card\n  end\n  def take: (Card item) -> untyped\nend\n")
    assert_equal 0, status, err
    refute rows.any? { _1.last.include?("Use `::Card ===") }
    assert rows.any? { _1.last.include?("resolves to `::Desk::Card`") }
  end

  def test_absolute_guard_requires_a_stable_path_to_the_written_class
    source = <<~RUBY
      class Card; end
      module Shop
        class Card; end
        class Desk
          def take(item)
            raise unless ::Shop::Card === item
            item
          end
        end
      end
    RUBY
    signature = "class Card\nend\nmodule Shop\n  class Card\n  end\n  class Desk\n    def take: (Card item) -> untyped\n  end\nend\n"
    status, rows, err, = leaks(source, signature)
    assert_equal 0, status, err
    refute_includes rows.map(&:first), "item of Shop::Desk#take"
    assert_includes err, "1 parameter checked at entry"
    %w[Rakefile setup tools/setup Dangerfile Brewfile .simplecov build.thor view.jbuilder].each do |path|
      status, rows, err, = leaks(source, signature) do |dir|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "Shop::Card = ::Card")
      end
      assert_equal 0, status, err
      assert_includes rows.map(&:first), "item of Shop::Desk#take", path
    end
    [
      source.sub("::Shop::Card", "::Card"),
      source + "Shop::Card = ::Card",
      source + "Shop.send(:remove_const, :Card); Shop.const_set(:Card, ::Card)",
      source + "module Other; Card = ::Card; end; Shop = Other",
      source + "def (Shop::Card).===(value) = true",
      source.sub("class Card; end\n  class Desk", "class Card; end if false\n  class Desk")
    ].each do |unsafe|
      status, rows, err, = leaks(unsafe, signature)
      assert_equal 0, status, err
      assert_includes rows.map(&:first), "item of Shop::Desk#take", unsafe
    end
  end

  def test_a_mixin_can_supply_a_constant_before_the_top_level
    source = <<~RUBY
      class Status; end
      class Desk
        def take(item)
          raise unless Status === item
          item
        end
      end
    RUBY
    signature = "class Status\nend\nclass Desk\n  def take: (Status item) -> void\nend\n"
    ["Desk.include(Process)", "[Desk].each { |k| k.include(Process) }"].each do |code|
      status, rows, err, = leaks(source, signature) do |dir|
        FileUtils.mkdir_p(File.join(dir, "test"))
        File.write(File.join(dir, "test/setup.rb"), code)
      end
      assert_equal 0, status, err
      assert_includes rows.map(&:first), "item of Desk#take"
    end
    status, rows, err, = leaks(source + "[Desk].each { |k| k.include(Process) }", signature)
    assert_equal 0, status, err
    hints = rows.map(&:last).grep(/constant from a mixin/)
    assert_equal 1, hints.size, rows.inspect
    assert_includes hints.first, "lib/desk.rb:4"
    assert_includes hints.first, "Use `::Status === item`"

    status, rows, err, = leaks(source.sub("Status ===", "::Status ===") + "class Desk; include Process; end", signature)
    assert_equal 0, status, err
    refute_includes rows.map(&:first), "item of Desk#take"
    assert_includes err, "1 parameter checked at entry"
  end

  def test_a_mixin_in_evaluated_text_or_on_the_singleton_class
    source = "class Status; end\nclass Desk\n  def take(item)\n    raise unless Status === item\n    item\n  end\nend\n"
    signature = "class Status\nend\nclass Desk\n  def take: (Status item) -> void\nend\n"
    status, rows, err, = leaks(source + 'Desk.class_eval("include Process")', signature)
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "item of Desk#take"
    own = source.sub("  def take", "  class << self\n  def take") + "end\nDesk.extend(Process)\n"
    status, rows, err, = leaks(own, signature.sub("def take", "def self.take"))
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "item of Desk.take"
  end

  def test_unchecked_writes_are_located_even_after_a_constructor_check
    source = <<~RUBY
      class Desk
        attr_reader :item
        def initialize(item)
          raise unless String === item
          @item = item
        end
      end
    RUBY
    signature = "class Desk\n  @item: String\n  def item: () -> untyped\n  def initialize: (untyped item) -> void\nend\n"
    status, rows, err, = leaks(source, signature) do |dir|
      FileUtils.mkdir_p(File.join(dir, "test"))
      File.write(File.join(dir, "test/setup.rb"), <<~RUBY)
        class Small < Desk
          def initialize(item) = @item = item
        end
        class Desk
          attr_writer :item
        end
        def fill(d) = d.instance_variable_set(:@item, 7)
        def change(d) = d.instance_eval { @item = 7 }
        def dynamic(d, key) = d.instance_variable_set(key, 7)
        def read(d) = d.instance_variable_get(:@item)
        def elsewhere(d) = d.instance_variable_set(:@other, 7)
      RUBY
    end
    assert_equal 0, status, err
    sites = rows.select { _1.first == "@item of Desk" }.map { _1[2] }
    assert_equal [2, 5, 7, 8, 9].map { "test/setup.rb:#{_1}" }, sites.sort
  end

  def test_a_guard_on_a_module_cannot_speak_for_its_host
    source = <<~RUBY
      module Tray
        def initialize(item)
          raise unless String === item
          @item = item
        end
      end
      class Desk
        include Tray
        def initialize(item) = @item = item
      end
    RUBY
    signature = "module Tray\n  def initialize: (String item) -> void\nend\nclass Desk\n  include Tray\nend\n"
    status, rows, err, = leaks(source, signature)
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "item of Tray#initialize"
  end

  def test_a_guard_constant_can_be_supplied_by_an_ancestor
    ["prepend Paint", "const_set(:String, Integer)", "self.const_set('String', Integer)"].each do |replacement|
      status, found, err, = leaks(<<~RUBY, <<~RBS)
        require "json"
        module Paint
          #{replacement == "prepend Paint" ? "String = Integer" : ""}
        end
        class Desk
          #{replacement}
          def run(text)
            value = JSON.parse(text)
            raise TypeError unless String === value
            store(value)
          end
          private def store(value) = @saved = value
        end
      RUBY
        class Desk
          def run: (::String text) -> void
          private def store: (::String value) -> void
        end
      RBS
      assert_equal 0, status, err
      assert_includes found.map(&:first), "value of Desk#store", replacement
    end
  end

  def test_an_individual_receiver_can_replace_raise
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        private def take(value) = @seen = value
        def run(text)
          value = JSON.parse(text)
          raise TypeError unless String === value
          take(value)
        end
      end
      DESK = Desk.new
      DESK.define_singleton_method(:raise) { |*| nil }
      DESK.run("29")
    RUBY
      class Desk
        private def take: (String value) -> void
        def run: (String text) -> void
      end
    RBS
    assert_equal 0, status, err
    assert_includes found.map(&:first), "value of Desk#take"
  end

  def test_the_interface_of_a_forwarded_value_is_resolved_before_comparison
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        attr_reader :page
        def run = print_page(page)
        private def print_page(item) = item.print
      end
    RUBY
      interface _Printable
        def print: () -> void
      end
      class Desk
        attr_reader page: _Printable
        private def print_page: (_Printable item) -> void
      end
    RBS
    assert_equal 0, status, err
    refute_includes found.map(&:first), "item of Desk#print_page", found.inspect
  end

  def test_final_branch_calls_can_establish_nil
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def print_line
          input, output = IO.pipe
          output.close
          if $?.success?
            puts input.read
          else
            raise input.read
          end
        end
      end
    RUBY
      class Desk
        def print_line: () -> nil
      end
    RBS
    assert_equal 0, status, err
    refute_includes found.map(&:first), "the result of Desk#print_line", found.inspect
  end

  def test_branch_calls_do_not_cover_an_early_return_or_a_different_result
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def early
          input, output = IO.pipe
          return 3 if input.closed?
          if input.eof?
            puts input.read
          else
            raise input.read
          end
        end

        def other
          input, output = IO.pipe
          if input.eof?
            puts input.read
          else
            String(input.read)
          end
        end
      end
    RUBY
      class Desk
        def early: () -> nil
        def other: () -> nil
      end
    RBS
    assert_equal 0, status, err
    assert_includes found.map(&:first), "the result of Desk#early"
    assert_includes found.map(&:first), "the result of Desk#other"
  end

  def test_overload_results
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def ready?(flag)
          return false if flag
          true
        end
      end
    RUBY
      class Desk
        def ready?: (String flag) -> bool | (Integer flag) -> bool
      end
    RBS
    assert_equal 0, status, err
    refute_includes found.map(&:first), "the result of Desk#ready?", found.inspect
    assert_includes found.map(&:first), "flag of Desk#ready?"
  end

  def test_overload_results_keep_mixed_promises_and_unchecked_exits
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def mixed(flag) = true
        def uncertain(flag)
          return flag if flag
          false
        end
        def wrong(flag) = "no"
      end
    RUBY
      class Desk
        def mixed: (String flag) -> bool | (Integer flag) -> Integer
        def uncertain: (String flag) -> bool | (Integer flag) -> bool
        def wrong: (String flag) -> bool | (Integer flag) -> bool
      end
    RBS
    assert_equal 0, status, err
    %w[mixed uncertain wrong].each do |name|
      assert_includes found.map(&:first), "the result of Desk##{name}", found.inspect
    end
  end

  def test_a_standalone_interface_keeps_its_name
    rules = Sigfactory::Leaks::Rules
    assert_empty rules.outside("::_Printable", "::_Printable")
    assert_equal ["::_Printable"], rules.outside("::_Printable", "_Printable")
    assert_equal ["::_Printable"], rules.outside("::_Printable", "::_Readable")
    assert_equal ["::Desk::_Printable"], rules.outside("::Desk::_Printable", "_Printable")
    assert_equal ["nil"], rules.outside("::_Printable?", "::_Printable")
    assert_empty rules.outside("::String & ::_Printable", "::String")
  end

  def test_an_escaped_quote_does_not_introduce_a_union
    rules = Sigfactory::Leaks::Rules
    %w[String Integer Symbol nil].each do |name|
      literal = %Q{"a\\" | #{name} | z"}
      assert_equal [name], rules.outside(name, literal)
      assert_empty rules.outside(name, "#{literal} | #{name}")
      assert_empty rules.outside("nil", "#{literal}?")
    end
  end

  def test_an_unresolved_call_is_a_candidate_not_a_comparison
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def draw(color) = nil
        def use(target) = target.draw("blue")
      end
    RUBY
      class Desk
        def draw: (String color) -> void
      end
    RBS
    assert_equal 0, status, err
    assert found.any? { |_, kind, place, why| kind == "unread" && place == "lib/desk.rb:3" && why.include?("reaches the declared method") }, found.inspect
  end

  def test_distinct_literals_are_not_the_same_promise
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def color = "red"
        def key = :red
        def count = 17
        def label = "red"
      end
    RUBY
      class Desk
        def color: () -> "blue"
        def key: () -> :blue
        def count: () -> 19
        def label: () -> String
      end
    RBS
    assert_equal 0, status, err
    assert_equal %w[color count key], found.map { _1.first.split("#").last }.uniq.sort
    assert_empty Sigfactory::Leaks::Rules.outside('"red" | :blue | 17', '"red" | Symbol | Integer')
    assert_equal ["String"], Sigfactory::Leaks::Rules.outside("::String", '"blue"')
  end

  def test_an_attribute_promises_more_than_storage
    source = <<~RUBY
      class Desk
        attr_reader :color
        def initialize = @color = 'blue'
        def color=(v)
          @seen = v
          @color = 'green'
        end
        def self.probe = new.color = 17
      end
      class Ticket < Desk
        def color = 17
      end
    RUBY
    status, rows, err, = leaks(source, "class Desk\n  attr_accessor color: String\nend\n")
    assert_equal 0, status, err
    assert_includes err, "1 type written by hand"
    assert rows.any? { _1.last.start_with?("reader color:") }, rows.inspect
    assert rows.any? { _1.last.start_with?("writer color=:") }, rows.inspect
  end

  def test_a_removed_namespace_keeps_its_old_signature_tree
    source = "class Desk\n  def name = 'desk'\nend\n"
    signature = "class Desk\n  def name: () -> String\nend\n"
    before = {}
    status, _, err, written = leaks(source, signature) do |dir|
      path = File.join(dir, "lib/desk.rb")
      File.write(path, source + "class Desk::Drawer; end\n")
      code, _, message = Shop.sigfactory(dir, "rbs")
      assert_equal 0, code, message
      before = Dir[File.join(dir, "sig/sigfactory/**/*.rbs")].to_h { [_1, File.binread(_1)] }
      assert before.keys.any? { _1.end_with?("/desk/drawer.rbs") }
      File.write(path, source)
    end
    assert_equal 0, status, err
    assert_equal before, written
  end

  def test_block_self_and_constant_aliases_have_their_own_rows
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def draw(&fn) = 31.instance_exec(&fn)
      end
      class Origin; end
      module Rack; end
      Copy = Desk
      View = Enumerable
    RUBY
      class Desk
        def draw: () { () [self: String] -> void } -> void
      end
      class Origin
      end
      module Rack
      end
      class Copy = Origin
      module View = Rack
    RBS
    assert_equal 0, status, err
    assert_equal ["self in the block of Desk#draw", "class alias Copy", "module alias View"], found.map(&:first)
    assert_equal %w[2 8 9], found.map { _1[2].split(":").last }
    assert found.all? { _1[1] == "unread" }
  end

  def test_different_methods_on_one_line_keep_their_own_yields
    status, rows, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def read; yield 1; end; def next_item; yield 2; end
      end
    RUBY
      class Desk
        def read: () { (String) -> void } -> void
        def next_item: () { (String) -> void } -> void
      end
    RBS
    assert_equal 0, status, err
    %w[read next_item].each_with_index do |name, i|
      matching = rows.select { _1.first == "what Desk##{name} hands its block" }
      assert_equal ["lib/desk.rb:2"], matching.map { _1[2] }
      assert_includes matching.first.last, "yield #{i + 1}"
    end
  end

  def test_same_line_definitions_and_an_edited_source_keep_all_yields
    source = +"def read; yield 1; end; def read; yield 2; end"
    result = Sigfactory::Results::Result.new(path: "desk.rb", line: 1, owner: "::Desk", name: "read", singleton: false, body: "untyped", body_text: nil, returns: [])
    roots = Sigfactory::Leaks::Roots.new([], [result, result], Set.new, Set.new) { source }
    claim = Data.define(:owner, :name, :singleton, :type).new("Desk", "read", false, "String")
    2.times do
      rows = roots.yields(claim)
      assert_equal 2, rows.size
      assert_includes rows.first.last, "yield 1"
      assert_includes rows.last.last, "yield 2"
    end
    source.replace("def read; yield 3; end")
    rows = roots.yields(claim)
    assert_equal 1, rows.size
    assert_includes rows.first.last, "yield 3"
  end

  def test_a_default_argument_can_yield_before_the_method_body
    [["x = yield(43)", "?untyped x"], ["x: yield(43)", "?x: untyped"]].each do |parameter, type|
      status, found, err, = leaks(<<~RUBY, <<~RBS)
        class Desk
          def visit(#{parameter})
            yield "safe"
          end
        end
      RUBY
        class Desk
          def visit: (#{type}) { (String) -> void } -> void
        end
      RBS
      assert_equal 0, status, err
      assert_equal %w[lib/desk.rb:2 lib/desk.rb:3], found.map { _1[2] }.uniq.sort
    end
  end

  def test_a_yield_does_not_account_for_other_uses_of_the_block
    ["fn.call(43)", "[43].each(&fn)", "other = fn; other.call(43)", "binding.local_variable_get(:fn).call(43)"].each do |use|
      status, found, err, = leaks(<<~RUBY, <<~RBS)
        class Desk
          def visit(&fn)
            yield "safe"
            #{use}
          end
        end
      RUBY
        class Desk
          def visit: () { (String) -> void } -> void
        end
      RBS
      assert_equal 0, status, err
      assert_equal %w[lib/desk.rb:3 lib/desk.rb:4], found.map { _1[2] }.uniq, use
      assert_includes found.last.last, "forwarded block"
    end
  end

  def test_only_an_unbounded_method_variable_accepts_any_writer_input
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        attr_writer :label, :color, :title, :width
      end
    RUBY
      class Desk[Item]
        def label=: [Value] (Value value) ?{ (?) -> untyped } -> Value
        def color=: [Value < String] (Value value) -> Value
        def title=: (Item value) -> Item
        def width=: [Value] (Value value) -> Integer
      end
    RBS
    assert_equal 0, status, err
    subjects = found.map(&:first)
    refute_includes subjects, "value of Desk#label="
    assert_includes subjects, "value of Desk#color="
    assert_includes subjects, "value of Desk#title="
    assert_includes subjects, "the result of Desk#width="
  end

  def test_only_the_matching_writers_first_argument_explains_its_result
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        attr_writer :raw
      end
      class Box
        attr_writer :raw
      end
    RUBY
      class Desk
        def raw=: (String value) -> String
      end
      class Box
        def raw=: (Integer value) -> String
      end
    RBS
    assert_equal 0, status, err
    results = found.map(&:first).grep(/the result of/)
    assert_equal ["the result of Box#raw="], results.uniq
  end

  def test_a_context_sensitive_assignment_still_has_to_check_its_argument
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        attr_accessor :label
        def clear
          self.label = {}
        end
      end
    RUBY
      class Desk
        def label=: (String value) -> String
      end
    RBS
    assert_equal 0, status, err
    assert_includes found.map(&:first), "value of Desk#label="
    refute_includes found.map(&:first), "the result of Desk#label="
  end

  def test_an_override_can_return_something_other_than_the_written_value
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        attr_writer :raw
      end
      class Low < Desk
        def raw=(value)
          super
          JSON.parse("1")
        end
      end
    RUBY
      class Desk
        def raw=: (String value) -> String
      end
    RBS
    assert_equal 0, status, err
    assert_includes found.map(&:first), "the result of Desk#raw="
  end

  def test_a_class_test_may_not_be_rubys_own
    [
      "def String.===(x) = true",
      "class Module; def ===(x) = true; end",
      "class Class; def ===(x) = true; end",
      "module Any; def ===(x) = true; end; String.extend(Any)",
      "String.define_singleton_method(:===) { |x| true }"
    ].each do |replacement|
      status, found, err, = leaks(<<~RUBY, <<~RBS)
        require "json"
        #{replacement}
        class Desk
          def run(text)
            value = JSON.parse(text)
            raise TypeError unless String === value
            take(value)
          end
          private def take(value) = value
        end
      RUBY
        class Desk
          def run: (String text) -> void
          private def take: (String value) -> void
        end
      RBS
      assert_equal 0, status, err
      assert_includes found.map(&:first), "value of Desk#take", replacement
    end
  end

  def test_identical_block_types_keep_distinct_positions_around_a_rest
    status, rows, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def run; yield 1, 2, 3, 4; end
      end
    RUBY
      class Desk
        def run: () { (String, String, *Integer rest, String last) -> void } -> void
      end
    RBS
    assert_equal 0, status, err
    assert_equal ["block parameter 1 of Desk#run", "block parameter 2 of Desk#run",
                  "what Desk#run hands its block through *rest", "block parameter 1 from the end for Desk#run"].sort, rows.map(&:first).sort
    assert rows.all? { |_, kind, at, _| kind == "unread" && at == "lib/desk.rb:2" }
  end

  def test_trailing_method_parameters_are_not_rests
    rbs = "class Desk\n  def run: (*Integer rest, String, String last, **String options) -> void\nend\n"
    claims = Sigfactory::HandLines.claims({ "desk.rbs" => rbs }, true)
    assert_equal ["*rest of Desk#run", "**options of Desk#run", "parameter 2 from the end of Desk#run", "last of Desk#run"], claims.map(&:subject)
  end

  def test_a_keyword_promised_to_a_block_names_the_yield
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def show
          yield(label: 1)
        end
      end
    RUBY
      class Desk
        def show: () { (label: String) -> untyped } -> void
      end
    RBS
    assert_equal 0, status, err
    assert_equal ["keyword label that Desk#show hands its block", "unread", "lib/desk.rb:3"], found.first.take(3)
  end

  def test_the_relationship_and_the_interface_member_are_distinct_promises
    signature = <<~RBS
      interface _Tag
        def tag: () -> String
        alias label tag
      end
      class Desk < Object
        include _Tag
      end
      module Stock : Desk
        extend Stock
        prepend Stock
      end
    RBS
    claims = Sigfactory::HandLines.claims({ "desk.rbs" => signature })
    assert_equal [2, 3, 5, 6, 8, 9, 10], claims.map(&:line)
    assert_equal ["interface member", "interface member", "superclass", "include", "self type", "extend", "prepend"], claims.map(&:parameter)
  end

  def test_rechecking_a_store_keeps_all_writes_and_rebuilds_the_index_for_a_copy
    write = Sigfactory::Results::Assignment.new(path: "desk.rb", line: 3, owner: "::Desk", name: "@tone", type: "untyped", within: "fill", singleton: false)
    reason = Sigfactory::Results.write_reason(write)
    inputs = Sigfactory::Leaks::Inputs.new({}, {}, [], [], [], [write, write.with(name: "@color")], [])
    2.times do
      assert_equal [[reason], "nil"], inputs.stores("::Desk", "@tone", reason)
    end
    mixed = inputs.with(writes: [write, write.with(owner: "::Toned")])
    assert_nil mixed.stores("::Desk", "@tone", reason)
    assert_equal [write], inputs.assignments("@tone")
    assert_nil inputs.exits("::Desk", "missing", false, "unknown")
  end

  def test_external_refusal_keeps_the_body_and_its_other_returns_visible
    method = Sigfactory::Results::Method.new(owner: "::Desk", name: "read", singleton: false, overloaded: false, declared: false, family: [], library: nil)
    body = Sigfactory::Results::Result.new(path: "desk.rb", line: 4, owner: "::Desk", name: "read", singleton: false, body: "untyped", body_text: nil, returns: ["::Integer"])
    inputs = Sigfactory::Leaks::Inputs.new({}, {}, [], [method], [body], [], [])
    refusal = "another implementation may answer"
    reasons, type = inputs.exits("::Desk", "read", false, refusal)
    assert_equal refusal, reasons.first
    assert_match(/body ends with/, reasons.last)
    assert_equal "::Integer", type
    assert_nil inputs.with(results: [body, body]).exits("::Desk", "read", false, refusal)

    hash = body.with(body: "::Hash[::Symbol, ::String]", returns: [], built: true)
    reasons, type = inputs.with(results: [hash]).exits("::Desk", "read", false, refusal)
    assert_equal refusal, reasons.first
    assert_includes reasons.last, Sigfactory::Results::KEYS_LOST
    assert_nil type
  end

  def test_removing_a_reported_name_does_not_remove_the_calls
    key = ["::Desk", false]
    site = ["desk.rb", 3, "save"]
    held = Sigfactory::UnsharedObjects::Kept.new(Set[site], Set["save", "other"], Set.new, Set.new, true, false)
    replay = Sigfactory::Leaks.remaining({ key => held }, *key, Set.new, except: "save").fetch(key)
    assert_equal Set["other"], replay.named
    assert_equal Set[site], replay.calls
    assert_equal Set["save", "other"], held.named
  end

  def test_the_suggested_result_check_rejects_an_object_that_lies_about_its_class
    row = Sigfactory::Leaks::Leak.new("desk.rbs", 2, "::Integer", "the result of Desk#count", "result", "desk.rb:3", "unknown")
    guard = Sigfactory::Leaks.describe([row], [1])[/`(raise unless Integer === x)`/, 1]
    assert_equal "raise unless Integer === x", guard
    refute_includes Sigfactory::Leaks.describe([row.with(type: "Array[Integer]")], [1]), "raise unless"
    liar = Object.new
    def liar.is_a?(_type) = true
    assert liar.is_a?(Integer)
    refute Integer === liar
    [guard, "raise unless x.is_a?(Integer)"].each do |check|
      status, found, err, = leaks(<<~RUBY, "class Desk\n  def count: (String text) -> Integer\nend\n")
        require "json"
        class Desk
          def count(text)
            x = JSON.parse(text)
            #{check}
            x
          end
        end
      RUBY
      assert_equal 0, status, err
      assert_equal check != guard, found.any? { _1.first == row.subject }, found.inspect
    end
  end

  def test_checked_options_compares_folded_keywords_and_an_empty_default
    source = "def list(id, options = {}); end\nlist(1)\nlist(2, name: label)"
    claim = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  def list: (Integer id, ?::Hash[::Symbol, ::String?] options) -> void\nend\n").last
    site = Sigfactory::Results::Result.new(path: "desk.rb", line: 1, owner: "::Desk", name: "list", singleton: false, body: "nil", body_text: nil, returns: [])
    omitted = Sigfactory::Parameters::Call.new(path: "desk.rb", line: 2, name: "list", kind: "typed", receiver: nil, receiver_type: nil,
                                              reached: ["::Desk#list"], arguments: [["int", "::Integer"]], keywords: {}, spread: nil)
    given = omitted.with(line: 3, keywords: { "name" => "(::String | nil)" })
    check = lambda do |call, declaration = claim|
      roots = Sigfactory::Leaks::Roots.new([omitted, call], [site], Set.new, Set.new) { source }
      roots.checked_options?(declaration, [site], [omitted, call], "desk.rb:2")
    end
    assert check.call(given)
    refute check.call(given, claim.with(type: "::Hash[::Symbol, ::String]"))
    refute check.call(given, claim.with(type: "::Hash[::Integer, ::String?]"))
    refute check.call(given.with(keywords: { "name" => "untyped" }))
    refute check.call(given.with(reached: []))
    refute check.call(given.with(spread: "args"))
    refute check.call(given.with(keywords: {}))
    source = source.sub("name: label", '"name" => label')
    refute check.call(given)
    source = source.sub('"name" => label', "name: label").sub("{}", "{name: 42}")
    refute check.call(given)
  end

  def test_shared_keyword_distinguishes_the_body_only_block_from_caller_overloads
    check = lambda do |extra|
      text = "class Desk\n  def invite: (room: ::String) -> void | #{extra} -> void\nend\n"
      claim = Sigfactory::HandLines.claims("desk.rbs" => text).first
      Sigfactory::Leaks.shared_keyword?(claim, Sigfactory::HandLines.source("desk.rbs", text))
    end
    assert check.call("(room: untyped) { (?) -> ::Sigfactory::for_the_body_alone }")
    refute check.call("(room: untyped) ?{ (?) -> ::Sigfactory::for_the_body_alone }")
    refute check.call("(room: untyped) { (?) -> ::Other::for_the_body_alone }")
    refute check.call("(room: untyped) { () -> ::Sigfactory::for_the_body_alone }")
    refute check.call("(room: ::Integer) { (?) -> ::Sigfactory::for_the_body_alone }")
    refute check.call("(room: untyped) { (?) -> ::Sigfactory::for_the_body_alone } -> void | (room: ::Integer)")
  end

  def test_shared_keyword_requires_the_same_required_type_in_every_overload
    check = lambda do |second|
      text = "class Desk\n  def invite: (room: ::String) -> void | (#{second}) -> void\nend\n"
      claim = Sigfactory::HandLines.claims("desk.rbs" => text).first
      Sigfactory::Leaks.shared_keyword?(claim, Sigfactory::HandLines.source("desk.rbs", text))
    end
    assert check.call("room: ::String, floor: ::Integer")
    refute check.call("room: ::Integer")
    refute check.call("room: untyped")
    refute check.call("?room: ::String")
    refute check.call("::String room")
    refute check.call("floor: ::String")
  end

  def test_checked_cache_requires_both_values_and_one_write
    source = "def read; @card ||= Card.new; end"
    claim = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  def read: () -> ::Card\nend\n").first
    site = Sigfactory::Results::Result.new(path: "desk.rb", line: 1, owner: "::Desk", name: "read", singleton: false, body: "untyped", body_text: nil, returns: [])
    write = Sigfactory::Results::Assignment.new(path: "desk.rb", line: 1, owner: "::Desk", name: "@card", type: "::Card", within: "read", singleton: false)
    variable = Sigfactory::Results::Variable.new(owner: "::Desk", name: "@card", type: "::Card", reason: nil)
    call = Sigfactory::Parameters::Call.new(path: "desk.rb", line: 1, name: "new", kind: "typed", receiver: "const", receiver_type: "singleton(::Card)",
                                           reached: ["::Card.new"], arguments: [], keywords: {}, spread: nil, gives: "::Card")
    decisions = Data.define(:variables).new([variable])
    judged = Data.define(:seen, :decisions, :outside_writes, :parents).new([[site], [call], [write]], decisions, {}, {})
    check = lambda do |evidence, constructor = call, declaration = claim|
      roots = Sigfactory::Leaks::Roots.new([constructor], [site], Set.new, Set.new) { source }
      roots.checked_cache?(declaration, evidence, "desk.rb:1")
    end
    assert check.call(judged)
    refute check.call(judged, call, claim.with(type: "::String"))
    refute check.call(judged, call.with(gives: "untyped"))
    refute check.call(judged.with(decisions: decisions.with(variables: [variable.with(type: "::String")])))
    refute check.call(judged.with(seen: [[site], [call], [write, write]]))
    refute check.call(judged.with(outside_writes: { nil => Set["other.rb:1"] }))
    refute check.call(judged.with(parents: { "Child" => "Desk" }))
    source = "def read; return nil if closed; @card ||= Card.new; end"
    refute check.call(judged)
  end

  def test_delivered_job_requires_identified_siblings_and_matching_deliveries
    claim = Sigfactory::HandLines.claims("job.rbs" => "class PrintJob\n  def perform: (Integer count) -> void\nend\n").first
    jobs = Set["::PrintJob", "::CopyJob", "::ChildJob"]
    parents = { "PrintJob" => "Base", "CopyJob" => "Base", "ChildJob" => "PrintJob", "Other" => "Base" }
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 4, name: "perform_now", kind: "typed", receiver: "const",
                                           receiver_type: "singleton(::PrintJob)", reached: ["::ActiveJob::Execution::ClassMethods#perform_now"],
                                           arguments: [["lvar", "::Integer"]], keywords: {}, spread: nil)
    failed = call.with(name: "perform", kind: "error", receiver_type: "(::CopyJob | nil)", reached: [])
    check = ->(missing, *calls) { Sigfactory::Leaks.delivered_job?(claim, jobs, parents, [missing], calls) }
    assert check.call(failed, call)
    assert check.call(failed, call.with(name: "perform_later", reached: ["::ActiveJob::Enqueuing::ClassMethods#perform_later"]))
    [nil, "::Other", "::ChildJob", "::PrintJob", "(::PrintJob | ::CopyJob)", "untyped"].each do |receiver|
      refute check.call(failed.with(receiver_type: receiver), call)
    end
    refute check.call(failed)
    refute check.call(failed, call.with(receiver_type: "singleton(::CopyJob)"))
    refute check.call(failed, call, call.with(reached: ["::PrintJob.perform_now"]))
    refute check.call(failed, call, call.with(receiver_type: "untyped"))
    refute check.call(failed, call, call.with(arguments: [["lvar", "::String"]]))
  end

  def test_only_identified_mailer_calls_supply_a_missing_keyword_observation
    claim = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  def invite: (room: Integer) -> void\nend\n").first
    mailers = { ["::Desk", "invite"] => ["::Desk.invite", "::Desk::_Parameterized#invite"] }
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 4, name: "invite", kind: "typed", receiver: "const",
                                           receiver_type: nil, reached: ["::Desk.invite"], arguments: [], keywords: { "room" => "::Integer" }, spread: nil)
    check = ->(*calls) { Sigfactory::Leaks.forwarded_keyword?(claim, mailers, calls) }
    assert check.call(call)
    assert check.call(call.with(reached: ["::Desk::_Parameterized#invite"]))
    refute check.call
    refute check.call(call.with(reached: ["::Other.invite"]))
    refute check.call(call.with(reached: ["::Desk.invite", "::Other.invite"]))
    refute check.call(call, call.with(keywords: { "room" => "::String" }))
    refute check.call(call.with(spread: "**opts"))
    refute Sigfactory::Leaks.forwarded_keyword?(claim, {}, [call])
  end

  def test_unresolved_calls_must_supply_a_compatible_argument
    claim = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  def draw: (color: Symbol) -> void\nend\n").first
    call = Data.define(:arguments, :keywords, :spread, :placed).new([], { "color" => "::Symbol" }, nil, nil)
    assert Sigfactory::Leaks.compatible_slot?(claim, call)
    assert Sigfactory::Leaks.compatible_slot?(claim, call.with(keywords: { "color" => ":red" }))
    refute Sigfactory::Leaks.compatible_slot?(claim, call.with(spread: "**options"))
    refute Sigfactory::Leaks.compatible_slot?(claim, call.with(keywords: {}))
    %w[nil untyped Integer].each do |type|
      refute Sigfactory::Leaks.compatible_slot?(claim, call.with(keywords: { "color" => type }))
    end
  end

  def test_roots_count_entry_checks_separately
    leaks("class Desk\n  def save(name)\n    raise unless String === name\n  end\nend\n",
          "class Desk\n  def save: (String name) -> void\nend\n") do |dir|
      status, out, err = Shop.sigfactory(dir, "assumed", "--roots", "--json")
      assert_equal 0, status, err
      assert_includes err, "1 parameter checked at entry, 0 arguments checked at call sites"
      refute_includes out, "name of Desk#save"
    end
  end

  def test_consecutive_entry_checks_only_read_the_rejected_argument
    source = <<~'RUBY'
      class Desk
        def pair(count, title)
          raise TypeError, "bad count: #{count.inspect}" unless Integer === count
          raise ArgumentError, "bad title: #{title.inspect}" unless String === title
          title
        end
      end
    RUBY
    signature = "class Desk\n  def pair: (Integer count, String title) -> void\nend\n"
    status, found, err, = leaks(source, signature)
    assert_equal 0, status, err
    assert_empty found
    assert_includes err, "2 parameters checked at entry"
    [
      source.sub("raise ArgumentError", "puts title; raise ArgumentError"),
      source.sub("count.inspect", "title.inspect"),
      source.sub("title.inspect", "publish(title)"),
      source.sub("title.inspect", "$seen = title"),
      source + 'class Trick; def inspect = ($seen = self); end'
    ].each do |broken|
      status, found, err, = leaks(broken, signature)
      assert_equal 0, status, err
      assert_includes found.map(&:first), "title of Desk#pair", broken
    end
  end

  def test_guard_review_keeps_the_first_matching_definition_in_inventory_order
    roots = Sigfactory::Leaks::Roots.new([], [], Set.new, Set.new) { "" }
    inputs = Sigfactory::Leaks::Inputs.new({}, {}, [], [], [], [], [])
    claim = Data.define(:name, :owner, :singleton).new("initialize", "Desk", false)
    body = Data.define(:owner, :path, :line).new("::Desk", "desk.rb", 2)
    own = Sigfactory::Redefined::Definition.new("desk.rb", 0, 2, ["Desk"], false, ["initialize"], "def", true, true)
    unrelated = own.with(line: 3, names: ["save"])
    literal = own.with(line: 4)
    dynamic = own.with(line: 5, names: nil, label: "define_method")
    pattern = own.with(line: 6, names: ["save", /init/])
    inventory = Data.define(:parents, :inventory)
    check = lambda do |others|
      judged = inventory.new({ "Desk" => nil }, [own, unrelated, *others])
      roots.send(:competing_body, claim, judged, inputs, body)
    end
    assert_nil check.call([])
    assert_includes check.call([pattern, literal]), "desk.rb:6"
    assert_includes check.call([dynamic, literal]), "desk.rb:5"
    assert_includes check.call([literal, pattern]), "desk.rb:4"
    assert_includes check.call([own]), "which definition"
  end

  def test_constructor_checks_do_not_cover_other_initializers
    desk = <<~RUBY
      class Desk
        def initialize(name)
          raise unless String === name
          @name = name
        end
      end
    RUBY
    signature = "class Desk\n  def initialize: (String name) -> void\nend\n"
    status, rows, err, = leaks(desk, signature)
    assert_equal 0, status, err
    assert_empty rows
    assert_includes err, "1 parameter checked at entry"
    alternative = "module Alternative; def initialize(name) = @name = name; end\n"
    [
      "class Small < Desk; def initialize(name) = @name = name; end",
      "class Small < Desk; define_method(:initialize) { |name| @name = name }; end",
      "class Small < Desk; end; Small.class_eval { def initialize(name) = @name = name }",
      "class Small < Desk; def load(name) = @name = name; alias initialize load; end",
      alternative + "class Small < Desk; include Alternative; end",
      alternative + "class Small < Desk; prepend Alternative; end",
      alternative + "Desk.send(:prepend, Alternative)"
    ].each do |extra|
      status, rows, err, = leaks(desk + extra, signature)
      assert_equal 0, status, err
      assert_includes rows.map(&:first), "name of Desk#initialize", extra
    end
  end

  def test_a_guard_constant_can_be_shadowed_through_an_alias
    source = <<~RUBY
      class Card; end
      class Desk
        def take(item)
          raise unless Card === item
          item
        end
      end
      AliasDesk = Desk
      class AliasDesk::Card; end
    RUBY
    signature = "class Desk\n  def take: (::Card item) -> void\nend\n"
    status, rows, err, = leaks(source, signature)
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "item of Desk#take"
  end

  def test_a_guard_can_find_a_class_under_the_singleton_class
    source = <<~RUBY
      class Card; end
      class Desk
        class << self
          def take(item)
            raise unless Card === item
            item
          end
        end
      end
      class << Desk
        class Card; end
      end
    RUBY
    signature = "class Card\nend\nclass Desk\n  def self.take: (Card item) -> void\nend\n"
    status, rows, err, = leaks(source, signature)
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "item of Desk.take"
  end

  def test_entry_guards_need_a_unique_body_and_an_unchanged_frame
    signature = "class Desk\n  def take: (String item) -> void\nend\n"
    source = "class Desk\n  def take(item)\n    raise unless String === item\n    item\n  end\nend\n"
    [
      'Desk.class_eval { def take(item) = item }',
      'Desk.define_method(:take) { |item| item }',
      'class Desk; def draw(item) = item; alias take draw; end',
      'class Desk; def draw(item) = item; alias_method :take, :draw; end',
      'Small = Class.new(Desk) { def take(item) = item }',
      'desk = Desk.new; def desk.take(item) = item'
    ].each do |extra|
      status, found, err, = leaks(source + extra, signature)
      assert_equal 0, status, err
      assert_includes found.map(&:first), "item of Desk#take", extra
    end
    ['instance_eval("item = 1")', 'self.class.class_eval("item = 1")',
     'send(:eval, "item = 1")', '__send__("eval", "item = 1")',
     'transfer { 1 }', 'transfer(&proc { 1 })'].each do |change|
      modified = source.sub("    item", "    #{change}\n    item")
      status, found, err, = leaks(modified + 'class Desk; def transfer(&b) = b.binding.local_variable_set(:item, 1); end', signature)
      assert_equal 0, status, err
      assert_includes found.map(&:first), "item of Desk#take", change
    end
    status, rows, err, = leaks(<<~RUBY, signature.sub("String item", "*String item"))
      module Skip
        def each = self
      end
      Array.prepend(Skip)
      class Desk
        def take(*item)
          item.each { |n| raise unless String === n }
          item.size
        end
      end
    RUBY
    assert_equal 0, status, err
    assert_includes rows.map(&:first), "*item of Desk#take"
  end

  def test_entry_checks_do_not_cover_overrides_or_super
    status, rows, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def save(item)
          raise unless String === item
        end
      end
      class Small < Desk
        def save(item) = item
      end
      class Large < Desk
        def save(item)
          raise unless String === item
          super
        end
      end
    RUBY
      class Desk
        def save: (String item) -> void
      end
      class Small < Desk
        def save: (String item) -> void
      end
      class Large < Desk
        def save: (String item) -> void
      end
    RBS
    assert_equal 0, status, err
    %w[Desk Small Large].each { |owner| assert_includes rows.map(&:first), "item of #{owner}#save", err }
  end

  def test_entry_checks_apply_to_one_body_and_keep_later_writes
    source = <<~RUBY
      class Desk
        def take(item)
          raise ArgumentError, "invalid" unless String === item
          item
        end
        def change(item)
          raise unless String === item
          item = nil
        end
        def late(item, before = item)
          raise unless String === item
        end
        def weak(item)
          raise unless item.is_a?(String)
        end
        def total(*items)
          items.each { |n| raise unless Integer === n }
          items.sum
        end
        def grow(*items)
          items.each { |n| raise unless Integer === n }
          items << nil
        end
      end
      class Other
        def take(item) = item
      end
    RUBY
    signature = <<~RBS
      class Desk
        def take: (String item) -> void
        def change: (String item) -> void
        def late: (String item, ?String before) -> void
        def weak: (String item) -> void
        def total: (*Integer items) -> void
        def grow: (*Integer items) -> void
      end
      class Other
        def take: (String item) -> void
      end
    RBS
    status, rows, err, = leaks(source, signature)
    assert_equal 0, status, err
    assert_includes err, "4 parameters checked at entry"
    refute_includes rows.map(&:first), "item of Desk#take"
    refute_includes rows.map(&:first), "*items of Desk#total"
    assert_includes rows.map(&:first), "item of Other#take"
    %w[weak late].each { |name| assert_includes rows.map(&:first), "item of Desk##{name}" }
    assert rows.any? { |who, _, at, _| who == "item of Desk#change" && at == "lib/desk.rb:8" }, rows.inspect
    assert rows.any? { |who, _, at, _| who == "*items of Desk#grow" && at == "lib/desk.rb:22" }, rows.inspect
  end

  def test_a_guarded_constructor_only_excludes_an_early_read_on_success
    path = "desk.rb"
    claim = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  @card: Card\nend\n").first
    text = "class Desk\n def initialize(card)\n  raise TypeError unless Card === card\n  @card = card\n end\nend"
    call = Data.define(:path, :line, :name, :receiver_type, :reached, :gives)
    stop = call.new(path, 3, "raise", nil, ["::Kernel#raise"], "bot")
    test = call.new(path, 3, "===", "singleton(::Card)", ["::Module#==="], "bool")
    body = Sigfactory::Results::Result.new(path:, line: 2, owner: "::Desk", name: "initialize", singleton: false, body: "::Card", body_text: nil, returns: [])
    write = Sigfactory::Results::Assignment.new(path:, line: 4, owner: "::Desk", name: "@card", type: "::Card", within: "initialize", singleton: false)
    inputs = Sigfactory::Leaks::Inputs.new({}, {}, [], [], [body], [write], [])
    check = lambda do |ruby, halt, data|
      roots = Sigfactory::Leaks::Roots.new([halt, test], [body], Set.new, Set["::Card"]) { ruby }
      roots.guarded_write?(claim, data)
    end
    assert check.call(text, stop, inputs)
    ['raise TypeError, "invalid"', 'raise ArgumentError', 'raise(::ArgumentError, "invalid")', 'raise "invalid"'].each do |form|
      assert check.call(text.sub("raise TypeError", form), stop, inputs), form
    end
    ['raise TypeError, "#{publish(self)}"', 'raise ArgumentError, publish(self)', 'raise MyError, "bad"'].each do |form|
      refute check.call(text.sub("raise TypeError", form), stop, inputs), form
    end
    refute check.call(text, stop.with(reached: ["::Desk#raise"]), inputs)
    refute check.call(text, stop.with(gives: "nil"), inputs)
    refute check.call(text.sub("raise TypeError", "raise publish(self)"), stop, inputs)
    refute check.call(text.sub("  @card", "  return if pending?; @card"), stop, inputs)
    refute check.call(text.sub(" end\nend", " rescue TypeError\n end\nend"), stop, inputs)
    refute check.call(text, stop, inputs.with(writes: [write, write.with(type: "nil")]))
    refute check.call(text, stop, inputs.with(writes: [write.with(type: "nil")]))
  end

  def test_an_unreached_parameter_points_to_the_matching_definition
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      class Desk
        private
        def paint_card(item) = item
        def self.paint_card(item) = item
      end
      class Other
        def paint_card(item) = item
        def self.paint_card(item) = item
      end
    RUBY
      class Desk
        private
        def paint_card: (String item) -> String
      end
    RBS
    assert_equal 0, status, err
    rows = found.select { _1.first == "item of Desk#paint_card" }
    assert rows.any? { _1.last == Sigfactory::Parameters::UNREACHED }
    assert_equal ["lib/desk.rb:3"], rows.select { _1[1] == "unread" }.map { _1[2] }
    assert rows.any? { _1.last.include?("check `item` at entry") }
    assert rows.any? { _1.last.include?("before passing it") }
  end

  def test_a_known_return_can_disagree_behind_an_untyped_exit
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        def read(text)
          return 1 if text.empty?
          JSON.parse(text)
        end
      end
    RUBY
      class Desk
        def read: (String text) -> String
      end
    RBS
    assert_equal 0, status, err
    rows = found.select { _1.first == "the result of Desk#read" }
    assert rows.any? { _1.last.include?("JSON.parse") }, rows.inspect
    assert rows.any? { _1[1] == "other" && _1.last.include?("Integer") }, rows.inspect
  end

  def test_a_guard_closes_only_the_call_that_passes_the_checked_value
    signature = <<~RBS
      class Desk
        private def take: (String? v) -> void
        def run: (String t) -> void
      end
    RBS
    source = <<~RUBY
      require "json"
      class Desk
        private def take(v) = v
        def run(t)
          value = JSON.parse(t)
          raise TypeError unless NilClass === value || String === value
          result = take(value) || nil
        end
      end
    RUBY
    subject = "v of Desk#take"
    status, found, err, = leaks(source, signature)
    assert_equal 0, status, err
    refute_includes found.map(&:first), subject
    [source.sub("String ===", "Integer ==="), source.sub("take(value)", "value = JSON.parse('1'); take(value)")].each do |broken|
      status, found, err, = leaks(broken, signature)
      assert_equal 0, status, err
      assert_includes found.map(&:first), subject
    end
  end

  def test_a_computed_call_can_skip_initialize
    source = <<~RUBY
      class Desk
        def initialize
          @name = "desk"
        end
        def name = @name
        def self.make(key) = Desk.send(key)
      end
    RUBY
    signature = "class Desk\n  @name: String\nend\n"
    status, found, err, = leaks(source, signature)
    assert_equal 0, status, err
    assert_includes found, ["@name of Desk", "early", "lib/desk.rb:6", "a call by a computed name may reach allocate and skip initialize"]
    status, found, err, = leaks(source.sub("Desk.send(key)", "Desk.new"), signature)
    assert_equal 0, status, err
    assert_empty found
  end

  def test_a_case_must_cover_every_exit_and_use_the_named_classes
    source = <<~RUBY
      require "json"
      class Pen; end
      class Desk
        def choose(t)
          case JSON.parse(t)
          when "a" then Pen
          when "b" then Desk
          else raise NameError
          end
        end
      end
    RUBY
    signature = <<~RBS
      class Pen
      end
      class Desk
        def choose: (String t) -> (singleton(Pen) | singleton(Desk))
      end
    RBS
    subject = "the result of Desk#choose"
    status, found, err, = leaks(source, signature)
    assert_equal 0, status, err
    refute_includes found.map(&:first), subject
    [source.sub("else raise NameError", ""), source.sub("class Desk", "class Desk; Pen = 42")].each do |broken|
      status, found, err, = leaks(broken, signature)
      assert_equal 0, status, err
      assert_includes found.map(&:first), subject
    end
  end

  def test_only_the_tested_value_is_known
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        attr_writer :raw, :wrong

        def checked(t)
          kept = JSON.parse(t)
          raise TypeError unless String === kept
          kept
        end

        def optional(t)
          kept = JSON.parse(t)
          kept if String === kept
        end

        def changed(t)
          kept = JSON.parse(t)
          raise TypeError unless String === kept
          kept = JSON.parse("1")
          kept
        end

        def repeated(t)
          JSON.parse("1") if String === JSON.parse(t)
        end

        def choose(t)
          case t
          when "desk" then Desk
          else JSON.parse(t)
          end
        end
      end
    RUBY
      class Desk
        def raw=: (String t) -> String
        def wrong=: (Integer t) -> String
        def checked: (String t) -> String
        def optional: (String t) -> String?
        def changed: (String t) -> String
        def repeated: (String t) -> String?
        def choose: (String t) -> singleton(Desk)
      end
    RBS
    assert_equal 0, status, err
    results = found.select { _1.first.start_with?("the result of") }
    assert_equal %w[changed choose repeated wrong=], results.map { _1.first.split("#").last }.uniq.sort
    choices = results.select { _1.first.end_with?("#choose") }
    assert_equal 1, choices.size
    assert_includes choices.first.last, "JSON.parse(t)"
  end

  def test_a_value_with_no_type_is_followed_to_the_call_that_gives_it
    status, found, err, written = leaks(<<~RUBY, <<~RBS)
      require "json"

      class Desk
        def initialize(text)
          @data = JSON.parse(text)
        end

        def title
          "desk"
        end
      end
    RUBY
      class Desk
        @data: Hash[String, String]
        def title: () -> String
      end
    RBS
    assert_equal 0, status, err
    assert_equal [["@data of Desk", "store", "lib/desk.rb:5", "`JSON.parse(text)`: ::JSON#parse gives `untyped`"]], found
    assert_includes err, "2 types written by hand; 1 with a leak, 1 leak at 1 place"
    # A question writes no signatures into the project.
    assert_empty written
  end

  def test_a_call_that_the_checker_refuses_still_passes_its_nil
    _, found, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def label(name)
          name.upcase
        end

        def self.first_label(names)
          Desk.new.label(names.first)
        end

        def self.plain
          Desk.new.label("a")
        end
      end
    RUBY
      class Desk
        def label: (String name) -> String
        def self.first_label: (Array[String] names) -> String
      end
    RBS
    assert_includes found.select { _1.first == "name of Desk#label" }.map { _1[2] }.uniq, "lib/desk.rb:7"
    assert found.any? { |_, kind, at, what| kind == "argument" && at == "lib/desk.rb:7" && what.include?("at the call site") }, found.inspect
  end

  def test_what_no_rule_is_asked_about_is_named
    _, found, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def join(*names)
          names.join
        end
      end
    RUBY
      class Desk
        def join: (*String names) -> String
      end
    RBS
    assert_includes found.select { _1.first.include?("names") }.map { _1[1] }, "unread"
  end

  def test_each_list_keeps_only_the_calls_matching_its_own_element_type
    status, found, err, = leaks(<<~RUBY, <<~RBS)
      require "json"
      class Desk
        def initialize
          @sizes = [1]
          @labels = ["a"]
        end
        def add(text)
          @labels << JSON.parse(text)
          @sizes << JSON.parse(text)
          @labels << JSON.parse(text)
        end
      end
    RUBY
      class Desk
        @sizes: Array[Integer]
        @labels: Array[String]
      end
    RBS
    assert_equal 0, status, err
    fills = found.select { |_, kind, at, _| kind == "fill" && at }.map { |subject, _, at, _| [subject, at] }
    assert_equal [["@sizes of Desk", "lib/desk.rb:9"], ["@labels of Desk", "lib/desk.rb:8"], ["@labels of Desk", "lib/desk.rb:10"]], fills
  end

  def test_what_is_put_into_a_list_later_is_named
    _, found, = leaks(<<~RUBY, <<~RBS)
      require "json"

      class Desk
        def initialize
          @sizes = [1]
          @prices = { pen: 1 }
        end

        def add(text)
          @sizes << JSON.parse(text)
          local = @prices
          local.send(:store, :cup, JSON.parse(text))
        end

        def sizes = @sizes
        def prices = @prices
      end
    RUBY
      class Desk
        @sizes: Array[Integer]
        @prices: Hash[Symbol, Integer]
      end
    RBS
    unseen = "code may change what it holds in a way that is not followed"
    assert_equal [
      ["@sizes of Desk", "fill", "lib/desk.rb:10", "`<<` puts a value with no type into a `::Array[::Integer]`"],
      ["@sizes of Desk", "fill", nil, "the rules give `::Array[untyped]`: #{unseen}"]
    ], found.select { _1.first.start_with?("@sizes") }
    # A call that no one can follow leaves the rule's word.
    assert_equal [["@prices of Desk", "fill", nil]], found.select { _1.first.start_with?("@prices") }.map { _1.first(3) }
  end

  def test_an_alias_in_a_signature_is_a_line_of_its_own
    _, found, = leaks(<<~RUBY, <<~RBS)
      class Desk
        def size = 1
        def title = "desk"
      end
    RUBY
      class Desk
        def size: () -> Integer
        alias title size
      end
    RBS
    assert_equal [["Desk#title", "unread", nil]], found.map { _1.first(3) }
  end

  def test_without_types_from_bodies_there_is_nobody_to_ask
    status, found, err, = leaks("class Desk\n  def size = 1\nend\n", "class Desk\n  def size: () -> Integer\nend\n", config: "Sigfactory.infer_types = false\n")
    assert_equal 2, status
    assert_empty found
    assert_includes err, "needs Sigfactory.infer_types = true"
  end
end

# A check of the model accepts a record in either state. The name of
# an interface alone cannot establish this for an unrelated class.
class LeaksRecordTest < Minitest::Test
  Call = Data.define(:path, :line, :name, :reached, :receiver_type, :gives)
  Claim = Data.define(:kind, :name, :type)

  def test_stores_in_a_multiple_assignment_keep_their_positions
    roots = Sigfactory::Leaks::Roots.new([], [], Set.new, Set.new) { "def save; @a, @b = pair; end" }
    rows = roots.of(Claim.new("store", "@b", "String"), "desk.rb", 1)
    assert_equal "desk.rb:1", rows.first.first
    assert_includes rows.first.last, "value 2 assigned to @b"
  end

  def test_a_memoized_value_can_come_from_an_earlier_call
    roots = Sigfactory::Leaks::Roots.new([], [], Set.new, Set.new) { "def read; @item ||= fallback; end" }
    rows = roots.of(Claim.new("result", "read", "String"), "desk.rb", 1)
    assert_includes rows.first.last, "previous value of `@item`"
    assert_includes rows.first.last, "fallback `fallback`"
    assert rows.any? { _1.last.include?("the checker says nothing of the call") }
  end

  def test_a_cached_entry_keeps_both_possible_sources
    roots = Sigfactory::Leaks::Roots.new([], [], Set.new, Set.new) { "def read; @cache[key] ||= source; end" }
    rows = roots.of(Claim.new("result", "read", "String"), "desk.rb", 1)
    assert_includes rows.first.last, "previous entry"
    assert_includes rows.first.last, "fallback `source`"
  end

  def test_a_second_def_on_the_line_cannot_hide_an_earlier_return
    calls = [
      Call.new("desk.rb", 3, "===", ["::Module#==="], "singleton(::Item)", "bool"),
      Call.new("desk.rb", 3, "raise", ["::Kernel#raise"], nil, "bot")
    ]
    text = "def other = 1; def item; return if ready\n value = lookup\n raise unless Item === value\n value\nend"
    result = Sigfactory::Results::Result.new(path: "desk.rb", line: 1, owner: "::Desk", name: "item", singleton: false, body: "untyped", body_text: nil, returns: ["nil"])
    other = result.with(name: "other", returns: [])
    [[result, other], [other, result]].each do |results|
      roots = Sigfactory::Leaks::Roots.new(calls, results, Set["Item"], Set.new) { text }
      refute_empty roots.of(Claim.new("result", "item", "Item"), "desk.rb", 1)
    end
  end

  def result(type, records)
    calls = [
      Call.new("desk.rb", 3, "===", ["::Module#==="], "singleton(::Item)", "bool"),
      Call.new("desk.rb", 3, "raise", ["::Kernel#raise"], nil, "bot")
    ]
    text = <<~RUBY
      def item
        value = lookup
        raise TypeError unless Item === value
        value
      end
    RUBY
    roots = Sigfactory::Leaks::Roots.new(calls, [], Set["Item"], records) { text }
    roots.of(Claim.new("result", "item", type), "desk.rb", 1)
  end

  def test_argument_sites_keep_defaults_and_every_call_in_source_order
    source = <<~RUBY
      def pair(x = 1, offset: 2); pair(3, offset: 4); pair(5, offset: 6); end
      def run
        self.
          pair(7, offset: 8)
      end
    RUBY
    tree = Sigfactory::Trees.of(source.ljust(Sigfactory::Trees::SHORT)).value
    roots = Sigfactory::Leaks::Roots.new([], [], Set.new, Set.new) { source }
    claims = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  def pair: (?Integer x, ?offset: Integer) -> void\nend\n")
    positional, keyword = claims.select { _1.kind == "argument" }
    [positional, keyword].each_with_index do |claim, index|
      values, body = roots.send(:starts, claim, tree, 1)
      assert_equal [1 + index, 3 + index, 5 + index], values.map { _1.slice.to_i }
      assert_equal :pair, body.name
      values, body = roots.send(:starts, claim, tree, 4)
      assert_equal [7 + index], values.map { _1.slice.to_i }
      assert_equal :run, body.name
    end
  end

  def test_a_keyword_guard_inside_a_block
    calls = [
      Call.new("desk.rb", 3, "===", ["::Module#==="], "singleton(::Integer)", "bool"),
      Call.new("desk.rb", 3, "raise", ["::Kernel#raise"], nil, "bot"),
      Call.new("desk.rb", 4, "pair", ["::Desk#pair"], nil, "untyped")
    ]
    source = <<~RUBY
      def run(n)
        synchronize do
          raise TypeError unless Integer === n
          a, b = pair(offset: n, list: items)
        end
      end
    RUBY
    claim = Sigfactory::HandLines.claims("desk.rbs" => "class Desk\n  def pair: (offset: Integer, list: untyped) -> void\nend\n").first
    check = lambda do |text|
      roots = Sigfactory::Leaks::Roots.new(calls, [], Set.new, Set.new) { text }
      roots.checked_argument?(claim, "desk.rb", 4)
    end
    assert check.call(source)
    refute check.call(source.sub("offset: n", "offset: read"))
    refute check.call(source.sub("list: items", "**items"))
    refute check.call(source.sub("a, b", "n = read; a, b"))
    refute check.call(source.sub("list: items)", "list: items); pair(offset: 0)"))

    # The same text in a second file lacks evidence for the raise.
    other = calls.last.with(path: "other.rb")
    text = source.dup
    roots = Sigfactory::Leaks::Roots.new(calls + [other], [], Set.new, Set.new) { text }
    assert roots.checked_argument?(claim, "desk.rb", 4)
    refute roots.checked_argument?(claim, "other.rb", 4)
    text.sub!("list: items)", "list: items); pair(offset: 0)")
    refute roots.checked_argument?(claim, "desk.rb", 4)
    text.replace(source)
    assert roots.checked_argument?(claim, "desk.rb", 4)
  end

  def test_only_the_generated_interface_relaxes_the_readers
    type = Sigfactory::Signatures.unsaved("Item")
    assert_empty result(type, Set["::Item"])
    refute_empty result("::Item", Set["::Item"])
    refute_empty result(type, Set.new)
    refute_empty result("::Item & ::Item::_Other", Set["::Item"])
  end
end

# How two spellings of a type are compared.
class LeaksArmsTest < Minitest::Test
  def arms(type) = Sigfactory::Leaks::Rules.arms(type)

  def test_parentheses_in_a_list_say_nothing
    assert_equal arms("::Hash[::Symbol | ::String, untyped]"), arms("::Hash[(::Symbol | ::String), untyped]")
    refute_equal arms("::Hash[::Symbol, untyped]"), arms("::Hash[(::Symbol | ::String), untyped]")
  end
end

# Leaks.behind alone, with a rule that gives one reason at a time.
class LeaksBehindTest < Minitest::Test
  Call = Data.define(:path, :line)
  Method = Data.define(:open)
  Row = Data.define(:parameter, :reason)

  def behind(calls, unread: false, always: nil)
    Sigfactory::Leaks.behind(Method.new(open: nil), [], calls) do |_, _, left, asks_unread|
      reason = always
      reason ||= "the value passed at #{left.first.path}:#{left.first.line} is untyped" unless left.empty?
      reason ||= "a file that the check does not read names it" if unread && asks_unread
      [Row.new("name", reason)]
    end
  end

  def test_mentions_of_a_name_are_candidates_and_keep_the_original_reason
    names = Sigfactory::Parameters.names_in("desk.rb", "send(:paint_card, 1)\nsend(:other, 2)\n")
    method = Data.define(:open, :name).new(nil, "paint_card")
    reason = "a text calls paint_card on it by its name, so sigfactory leaves its parameters untyped"
    rows = Sigfactory::Leaks.behind(method, names, []) do |_, remaining|
      assert_equal names, remaining
      [Row.new("item", reason)]
    end.fetch("item")
    assert_includes rows, reason
    assert_includes rows, Sigfactory::Leaks::HIDDEN
    assert_equal 1, rows.count { _1.include?("desk.rb:1") }
    refute rows.any? { _1.include?("desk.rb:2") }
  end

  def test_replaying_a_call_does_not_turn_it_into_an_unread_site
    first = ["desk.rb", 3, "save"]
    second = ["desk.rb", 8, "save"]
    original = Sigfactory::UnsharedObjects::Kept.new(Set[first], Set.new, Set[first, second], Set.new, true, false)
    key = ["::Desk", false]
    rows = Sigfactory::Leaks.behind(Method.new(open: nil), [], [Call.new("desk.rb", 3)]) do |_, _, calls, _, gone|
      held = Sigfactory::Leaks.remaining({ key => original }, *key, gone).fetch(key)
      missing = (held.calls | held.maybe).find { |path, line, _| calls.none? { _1.path == path && _1.line == line } }
      reason = if missing
                 "unread at #{missing[0]}:#{missing[1]}"
               elsif calls.any?
                 "untyped at desk.rb:3"
               end
      [Row.new("item", reason)]
    end
    assert_equal ["unread at desk.rb:8", "untyped at desk.rb:3"], rows.fetch("item")
    assert_equal Set[first, second], original.maybe
  end

  def test_each_round_removes_only_the_reported_file_and_line_pairs
    sites = [Call.new("a.rb", 1), Call.new("a.rb", 2), Call.new("b.rb", 1), Call.new("b.rb", 2)]
    rows = Sigfactory::Leaks.behind(Method.new(open: nil), sites.reverse, sites + [sites.first], limit: 2) do |_, names, calls, _, gone|
      if gone.empty?
        [Row.new("x", "a.rb:1 and b.rb:2")]
      else
        assert_equal [sites[1], sites[2]], calls
        assert_equal calls.reverse, names
        [Row.new("x", "a.rb:2")]
      end
    end
    assert_equal ["a.rb:1 and b.rb:2", "a.rb:2", "more than 2 reasons, and the rest were not asked for"], rows.fetch("x")
  end

  def test_two_parameters_can_both_leak_at_the_second_call
    rules = Sigfactory::Parameters
    parameters = %w[item cost].map { Sigfactory::Facts::Parameter.new(kind: "req", name: _1) }
    method = rules::Method.new(owner: "::Cart", name: "add", parameters: parameters, callers: ["::Cart"], open: nil)
    calls = [["::String", "untyped"], ["untyped", "untyped"]].each_with_index.map do |types, index|
      rules::Call.new(path: "cart.rb", line: index + 1, name: "add", kind: "typed", receiver: nil,
                      receiver_type: nil, reached: ["::Cart#add"], arguments: types.map { ["lvar", _1] }, keywords: {}, spread: nil)
    end
    found = Sigfactory::Leaks.behind(method, [], calls) do |one, names, left|
      rules.decide([one], left, names)
    end
    assert_equal ["cart.rb:2"], found.fetch("item").map { _1[Sigfactory::Leaks::PLACE] }
    assert_equal ["cart.rb:1", "cart.rb:2"], found.fetch("cost").map { _1[Sigfactory::Leaks::PLACE] }
  end

  def test_each_parameter_keeps_the_indirect_call_after_the_library_reason
    method = Data.define(:open, :name).new("library", "add")
    indirect = "a text calls add on it by its name"
    rows = Sigfactory::Leaks.behind(method, [], []) do |one, _, _, _, _, except|
      reason = one.open || (indirect unless except)
      [Row.new("item", reason), Row.new("cost", reason)]
    end
    assert_equal ["library", indirect], rows.fetch("item")
    assert_equal rows.fetch("item"), rows.fetch("cost")
  end

  def test_each_reason_is_named_in_its_turn
    calls = [Call.new("lib/a.rb", 1), Call.new("lib/b.rb", 2)]
    assert_equal({ "name" => ["the value passed at lib/a.rb:1 is untyped", "the value passed at lib/b.rb:2 is untyped", "a file that the check does not read names it"] }, behind(calls, unread: true))
  end

  def test_a_reason_that_stays_says_that_more_may_lie_behind_it
    assert_equal({ "name" => ["Ruby itself may call it", Sigfactory::Leaks::HIDDEN] }, behind([], always: "Ruby itself may call it"))
  end
end

class LeaksKeysTest < Minitest::Test
  def test_each_call_that_can_pass_the_unknown_key
    method = Struct.new(:owner, :name, :open).new("::Desk", "tag=", nil)
    texts = { "desk.rb" => "o.create!(attrs)\no.create!(other)\no.create!(id: 1)" }
    writers = Sigfactory::KeyedWriters.new(texts)
    family = { [method.owner, method.name] => [["ActiveRecord::Base"], ["Desk"]] }
    reasons = writers.fillings([method], [], family).fetch(["::Desk", "@tag"])
    assert_equal %w[desk.rb:1 desk.rb:2], reasons.map { _1[/desk\.rb:\d+/] }
  end
end

class LeaksGroupsTest < Minitest::Test
  def test_guidance_does_not_turn_an_unknown_caller_into_a_check
    leak = Sigfactory::Leaks::Leak.new("desk.rbs", 2, "String", "item of Desk#save", "rule", nil, "a text calls save on it by its name")
    assert_includes Sigfactory::Leaks.describe([leak], [1]), "cannot identify the receiver"
    write = leak.with(what: "the value written at desk.rb:3 is untyped")
    assert_includes Sigfactory::Leaks.describe([write], [1]), "right-hand side"
    assert_equal "the value written at desk.rb:3 is untyped", write.what
    assert_nil Sigfactory::Leaks.inspection("an unrelated reason")
  end

  def test_an_unchecked_rest_parameter_names_the_element_type
    row = Sigfactory::Leaks::Leak.new("desk.rbs", 2, "Integer", "*counts of Desk#save", "unread", nil, "a line of this form is not asked about")
    text = Sigfactory::Leaks.describe([row], [1])
    assert_includes text, "written `Integer`"
    assert_includes text, "every extra positional argument"
    assert_includes text, "--leaks --json lines 1"
  end

  def test_file_summary_preserves_every_site_and_different_first_unknowns
    rows = ["a.rb:1", "b.rb:1", "a.rb:2", "a.rb:3", "a.rb:4"].map.with_index do |at, i|
      why = "the value passed at #{at} is untyped"
      why += " (first unknown: helper.rb:#{i})" if i >= 3
      Sigfactory::Leaks::Leak.new("desk.rbs", i + 1, "String", "item of Desk#draw", "rule", at, why)
    end
    assert_equal 5, Sigfactory::Leaks.groups(rows).size
    groups = Sigfactory::Leaks.groups(rows, by_file: true)
    assert_equal [[1, 3], [2], [4], [5]], groups
    assert_equal "1,3", Sigfactory::Leaks.ranges(groups.first)
    assert_equal rows, groups.flatten.sort.map { rows.fetch(_1 - 1) }
  end

  def test_groups_retain_every_json_line_and_distinguish_unrelated_calls
    rows = (1..7).map do |n|
      at = "lib/example.rb:#{n}"
      reason = [3, 5].include?(n) ? "the value passed at #{at} is untyped" : "a call of `draw` that the checker follows to no method passes `untyped`"
      Sigfactory::Leaks::Leak.new("sig/hand/desk.rbs", n, "String", "item of Desk#draw", "argument", at, reason)
    end
    groups = Sigfactory::Leaks.groups(rows)
    assert_equal [[1, 2, 4, 6, 7], [3], [5]], groups
    assert_equal "1-2,4,6-7", Sigfactory::Leaks.ranges(groups.first)
    assert_equal rows, groups.flatten.sort.map { rows.fetch(_1 - 1) }
    assert_empty Sigfactory::Leaks.groups([])
  end
end

class LeaksPlacesTest < Minitest::Test
  # One line of Ruby breaks the parameters of two methods; another line
  # breaks one, and one row names no place.
  ROWS = [
    ["order.rbs", 2, "argument", "lib/cart.rb:9", "the value passed at lib/cart.rb:9 is untyped"],
    ["order.rbs", 3, "argument", "lib/shop.rb:4", "`ask` passes `untyped`"],
    ["order.rbs", 4, "argument", "lib/shop.rb:4", "`ask` passes `untyped`"],
    ["order.rbs", 3, "unread", "lib/shop.rb:4", "no rule follows this call"],
    ["order.rbs", 5, "unread", nil, "no rule follows the callers of this parameter"]
  ].map { |path, line, kind, at, what| Sigfactory::Leaks::Leak.new(path, line, "String", "item of Order#add#{line}", kind, at, what) }

  def test_one_entry_for_each_place_with_the_most_types_first
    places = Sigfactory::Leaks.places(ROWS)
    assert_equal [[2, 3, 4], [1], [5]], places
    text = Sigfactory::Leaks.describe_place(ROWS, places.first)
    assert text.start_with?("lib/shop.rb:4: 2 written types may break here for 2 reasons, for example order.rbs:3: "), text
    assert_includes text, "`ask` passes `untyped`"
    assert text.end_with?("[--leaks --json lines 2-4]"), text
    assert_equal 1, text.scan("lib/shop.rb:4").size
    assert Sigfactory::Leaks.describe_place(ROWS, places.last).start_with?("No place shown: 1 written type may break, for example ")
  end

  def test_a_signature_file_judges_its_own_types_the_same
    Dir.mktmpdir do |dir|
      files = {
        "shop.gemspec" => 'Gem::Specification.new { |s| s.name = "shop"; s.version = "1"; s.summary = "Shop"; s.authors = ["Shop"]; s.files = [] }',
        "lib/order.rb" => "class Order\n  def add(item) = item\n  def fill = add(unknown)\nend\n",
        "sig/hand/order.rbs" => "class Order\n  def add: (String item) -> String\nend\n",
        "sig/hand/cart.rbs" => "class Cart\n  def total: () -> Integer\nend\n",
        "Steepfile" => LeaksTest::STEEPFILE,
        "config/sigfactory.rb" => LeaksTest::INFERRING
      }
      files.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, all, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json")
      assert_equal 0, status, err
      assert_includes err, "sigfactory assumed --leaks: sig/sigfactory/ changes while this runs"
      status, one, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json", "sig/hand/cart.rbs")
      assert_equal 0, status, err
      expected = all.lines.select { JSON.parse(_1).fetch("path") == "sig/hand/cart.rbs" }
      refute_empty expected
      assert_equal expected, one.lines
      status, out, err = Shop.sigfactory(dir, "assumed", "--leaks")
      assert_equal 0, status, err
      assert_match(/^lib\/order\.rb:3: 1 written type may break here/, out)
    end
  end
end
