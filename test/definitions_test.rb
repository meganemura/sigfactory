# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/definitions"

# What Definitions says of a def in a file once Ruby has loaded it: the
# digest of its body, and whether its owner answers the name with it.
class DefinitionsTest < Minitest::Test
  SHEET = <<~RUBY
    module DefinitionsProbe
      class Sheet
        def fold(times) = times * 2

        def crease(at)
          at
        end

        def crease(at, deep = 1)
          [at, deep]
        end

        def tear = :torn

        def press = :flat

        def roll = :rolled
        undef_method :roll

        def self.blank = new

        class << self
          def ruled(lines) = lines
        end

        [1].each do
          def stamp = :stamped
        end
      end

      module Folding
        def halve = 1
      end

      class Card < Sheet
        include Folding
      end
    end
  RUBY

  OTHER = <<~RUBY
    module DefinitionsProbe
      module Loud
        def tear = super
      end

      class Sheet
        prepend Loud
        prepend(Module.new { def blank = super })

        def press = :pressed
      end
    end
  RUBY

  # A class that a call makes and a constant names, as Active Record's
  # TokenDefinition is: the key of its def follows the module alone.
  MADE = <<~RUBY
    module DefinitionsProbe
      Fold = Struct.new(:times) do
        def deep = times * 2

        def flat = 0
      end

      Fold.class_eval { def flat = 1 }
    end
  RUBY

  # What stands between a class and Sheet when Sheet's method is asked for.
  AHEAD = <<~RUBY
    module DefinitionsProbe
      class Card
        def fold(times) = super + 1
      end

      module Thick
        def tear = :thick
      end

      class Board < Sheet
        include Thick
      end

      class Scrap < Sheet
        undef_method :press
      end

      Sheet.attr_reader :weight
    end
  RUBY

  def setup
    @dir = File.realpath(Dir.mktmpdir)
    @file = File.join(@dir, "sheet.rb")
    File.write(@file, SHEET)
    File.write(File.join(@dir, "other.rb"), OTHER)
    Object.send(:remove_const, :DefinitionsProbe) if Object.const_defined?(:DefinitionsProbe)
    load @file
    load File.join(@dir, "other.rb")
  end

  def teardown = FileUtils.remove_entry(@dir)

  def running(key) = Sigfactory::Definitions.running(key, @file, SHEET, @dir)

  def test_inner_groups_can_change_the_receiver_of_an_inherited_helper
    %w[page expect].each do |name|
      override = lambda do |body|
        texts = {
          "spec/support/other.rb" => "module Other; def #{name}(*) = 2; end",
          "spec/features/book_spec.rb" => "RSpec.feature 'books' do; let(:shown) { #{name} }; context 'special' do; #{body}; end; end"
        }
        Sigfactory::Workspace.group_override(texts, Sigfactory::Redefined.definitions(texts), name)
      end
      [
        "def #{name}(*) = 1", "define_method(:#{name}) { 1 }", "alias #{name} first",
        "let(:#{name}) { 1 }", "let!('#{name}') { 2 }", "subject(:#{name}) { 3 }",
        "given(:#{name}) { 2 }", "subject!(helper_name) { 1 }", "include Other",
        "prepend Other", "describe('inside') { include ::Other }", "attr_reader :#{name}"
      ].each { |body| assert override.call(body), body }
      refute override.call("let(:title) { 1 }; subject { shown }; it { shown }")
      refute override.call("include Unrelated; def title = 1")
      text = { "spec/helper.rb" => "module RSpec::Rails::FeatureExampleGroup; def #{name}(*) = 2; end" }
      assert Sigfactory::Workspace.group_override(text, Sigfactory::Redefined.definitions(text), name)
    end
  end

  def test_session_readers_and_pool_can_change_after_boot
    changed = Sigfactory::Workspace::SPELLED.fetch("Capybara::DSL#page")
    %w[current_session specified_session session_pool].each do |reader|
      assert_match changed, "def Capybara.#{reader} = 1"
      assert_match changed, "class << Capybara; def #{reader} = 1; end"
      assert_match changed, "Capybara.define_singleton_method(:#{reader}) { 1 }"
      assert_match changed, "Capybara.singleton_class.define_method('#{reader}') { 1 }"
      assert_match changed, "module Other; def #{reader} = 1; end"
    end
    assert_match changed, "Capybara.send(:session_pool).default_proc = proc { 1 }"
    assert_match changed, "Capybara.send(:specified_session=, 1)"
    refute_match changed, "let(:shown) { page }; it { expect(page).to eq(shown) }"
  end

  def test_page_can_be_hidden_on_the_example_group
    override = lambda do |*sources|
      texts = sources.each_with_index.to_h { |text, i| ["spec/probe#{i}.rb", text] }
      Sigfactory::Workspace.group_override(texts, Sigfactory::Redefined.definitions(texts), "page")
    end
    assert override.call('RSpec.shared_context("extra") { def page = 42 }', 'RSpec.configure { |c| c.include_context "extra" }')
    assert override.call('RSpec.shared_context("extra") { let(:page) { 42 } }')
    assert override.call("class RSpec::Core::ExampleGroup; def page = 42; end")
    configured = "RSpec.configure { |c| c.include OtherPages }"
    assert override.call("module OtherPages; def page = 42; end", configured)
    refute override.call("module OtherPages; def title = 42; end", configured)
    refute override.call("class Book; def page = 42; end", configured)
    refute override.call('RSpec.shared_context("extra") { def title = 42 }')
  end

  def test_the_response_header_alias_must_still_name_the_rack_class
    source = <<~RUBY
      module Rack
        class Headers < Hash; end
      end
      module ActionDispatch
        class Response
          Headers = Rack::Headers
          def initialize
            @headers = Headers.new
          end
        end
      end
    RUBY
    scope = Module.new
    scope.module_eval(source, @file, 1)
    definitions = Sigfactory::Definitions.dup
    definitions.define_singleton_method(:constant) { |name| scope.const_get(name, false) }
    check = -> { definitions.running("ActionDispatch::Response#initialize@0", @file, source, @dir) }
    assert_equal ["active", nil], check.call
    response = scope.const_get("ActionDispatch::Response")
    response.send(:remove_const, :Headers)
    response.const_set(:Headers, Hash)
    assert_equal "displaced", check.call.first
  end

  def test_file_fixture_only_needs_kernel_on_test_cases
    source = <<~RUBY
      module ActiveSupport
        module Testing
          module FileFixtures
            def file_fixture(name) = Pathname.new(name)
          end
        end
        class TestCase
          include Testing::FileFixtures
        end
      end
    RUBY
    scope = Module.new
    scope.module_eval(source, @file, 1)
    definitions = Sigfactory::Definitions.dup
    definitions.define_singleton_method(:constant) { |name| scope.const_get(name, false) }
    check = -> { definitions.running("ActiveSupport::Testing::FileFixtures#file_fixture@0", @file, source, @dir) }
    host = Class.new(BasicObject)
    host.include(scope.const_get("ActiveSupport::Testing::FileFixtures"))
    assert_equal ["active", nil], check.call
    %w[ActiveSupport ActiveSupport::Testing ActiveSupport::Testing::FileFixtures].each do |name|
      owner = scope.const_get(name)
      owner.const_set(:Pathname, String)
      assert_equal "displaced", check.call.first
      owner.send(:remove_const, :Pathname)
    end
    child = Class.new(scope.const_get("ActiveSupport::TestCase"))
    child.undef_method(:raise)
    assert_equal "displaced", check.call.first
  end

  def test_expectation_target_constants_cannot_be_shadowed_inside_the_factory
    source = <<~RUBY
      module RSpec
        module Expectations
          class ExpectationTarget
            def self.for(value, block)
              block ? BlockExpectationTarget.new(block) : ValueExpectationTarget.new(value)
            end
          end
        end
      end
    RUBY
    scope = Module.new
    scope.module_eval(source, @file, 1)
    definitions = Sigfactory::Definitions.dup
    definitions.define_singleton_method(:constant) { |name| scope.const_get(name, false) }
    factory = scope.const_get("RSpec::Expectations::ExpectationTarget")
    check = -> { definitions.running("RSpec::Expectations::ExpectationTarget.for@0", @file, source, @dir) }
    assert_equal ["active", nil], check.call
    %i[ValueExpectationTarget BlockExpectationTarget].each do |name|
      factory.const_set(name, Array)
      assert_equal "displaced", check.call.first
      factory.send(:remove_const, name)
      assert_match Sigfactory::Workspace::SPELLED.fetch("RSpec::Matchers#expect"), "class RSpec::Expectations::ExpectationTarget; #{name} = Array; end"
    end
  end

  def test_expect_can_be_replaced_on_the_group_after_boot
    words = Sigfactory::Workspace::SPELLED.fetch("RSpec::Matchers#expect")
    providers = ['RSpec.shared_context("near")', 'RSpec.shared_examples("near")', 'shared_examples_for("near")',
                 'config.include_context "near"', 'RSpec::Core::ExampleGroup.class_eval']
    writes = ["def expect(x) = x", "define_method(:expect) { |x| x }", "alias_method :expect, :echo", "let(:expect) { 1 }"]
    providers.product(writes).each { |provider, write| assert_match words, "#{provider} { #{write} }" }
    ["expect(1)", "expect { 1 }", "RSpec.describe(Thing) { it { expect(nil) } }", "class ExampleGroupName; end"].each do |text|
      refute_match words, text
    end
  end

  def test_local_uses_the_outer_active_support
    source = <<~RUBY
      module ActiveSupport
        class TimeZone
          def local(*) = ActiveSupport::TimeWithZone.new
        end
      end
    RUBY
    scope = Module.new
    scope.module_eval(source, @file, 1)
    definitions = Sigfactory::Definitions.dup
    definitions.define_singleton_method(:constant) { |name| scope.const_get(name, false) }
    outer = scope.const_get(:ActiveSupport)
    zone = outer.const_get(:TimeZone)
    extra = Module.new
    zone.include(extra)
    check = -> { definitions.running("ActiveSupport::TimeZone#local@0", @file, source, @dir) }
    [zone, outer, extra].each do |owner|
      assert_equal ["active", nil], check.call
      owner.const_set(:ActiveSupport, Module.new)
      assert_equal "displaced", check.call.first
      owner.send(:remove_const, :ActiveSupport)
    end
    assert_equal ["active", nil], check.call
  end

  def test_page_requires_the_outer_session_provider
    source = <<~RUBY
      module Capybara
        module DSL
          def page = Capybara.current_session
        end
      end
    RUBY
    scope = Module.new
    scope.module_eval(source, @file, 1)
    definitions = Sigfactory::Definitions.dup
    definitions.define_singleton_method(:constant) { |name| scope.const_get(name, false) }
    outer = scope.const_get("Capybara")
    check = -> { definitions.running("Capybara::DSL#page@0", @file, source, @dir) }
    [outer.const_get(:DSL), outer, outer.singleton_class].each do |owner|
      assert_equal ["active", nil], check.call
      owner.const_set(:Capybara, Module.new { def self.current_session = 19 })
      assert_equal "displaced", check.call.first
      owner.send(:remove_const, :Capybara)
    end
    assert_equal ["active", nil], check.call
    extra = Module.new
    outer.const_get(:DSL).include(extra)
    assert_equal ["active", nil], check.call
    extra.const_set(:Capybara, Struct.new(:current_session).new(42))
    assert_equal "displaced", check.call.first
    extra.send(:remove_const, :Capybara)
    assert_equal ["active", nil], check.call
    more = Module.new
    outer.const_get(:DSL).prepend(more)
    assert_equal ["active", nil], check.call
    more.const_set(:Capybara, Struct.new(:current_session).new(23))
    assert_equal "displaced", check.call.first
    more.send(:remove_const, :Capybara)
    assert_equal ["active", nil], check.call
    changed = Sigfactory::Workspace::SPELLED.fetch("Capybara::DSL#page")
    assert_match changed, "module Capybara::DSL; module Capybara; end; end"
    assert_match changed, "Capybara::DSL::Capybara = Fake"
    assert_match changed, "module Extra; Capybara, X = Fake, 1; end"
    assert_match changed, "(x, Capybara::DSL::Capybara) = [1, Fake]"
    assert_match changed, "for Capybara::DSL::Capybara in [Fake]; end"
    assert_match changed, "for Capybara # shadow\n in [Fake]; end"
    assert_match changed, "Capybara::DSL.const_set(%s[Capybara], Fake)"
    assert_match changed, "extra.const_set(name, Fake)"
    assert_match changed, "extra.autoload(name, path)"
    assert_match changed, "stub_const(name, Fake)"
    assert_match changed, 'stub_const("Shelf::Capybara", Fake)'
    assert_match changed, "stub_const(Shelf, :Capybara, Fake)"
    refute_match changed, 'stub_const("Shelf::LIMIT", 3)'
    refute_match changed, "stub_const(Shelf, :LIMIT, 3)"
    assert_match changed, "Capybara::DSL.include Extra"
    assert_match changed, "Capybara::DSL.prepend Extra"
    assert_match changed, "module ExtraShelf::Capybara; end"
    assert_match changed, "class ::Outer::ExtraShelf::Capybara; end"
    assert_match changed, "Capybara::DSL.send(:include, ExtraShelf)"
    assert_match changed, "Capybara::DSL.__send__(:prepend, ExtraShelf)"
    assert_match changed, 'Capybara::DSL.const_set("Capybara", Fake)'
    assert_match changed, "Capybara::DSL.const_set(:Capybara, Fake)"
    refute_match changed, "# Capybara runs the browser"
    refute_match changed, "include Capybara::DSL"
    refute_match changed, "include ::Capybara::DSL"
  end

  def test_expect_must_still_be_the_definition_installed_on_matchers
    source = <<~RUBY
      module RSpec
        module Matchers
        end
        module Expectations
          module Syntax
            def self.enable(host)
              host.module_exec do
                def expect(value) = value
              end
            end
            enable(Matchers)
          end
        end
      end
    RUBY
    scope = Module.new
    scope.module_eval(source, @file, 1)
    definitions = Sigfactory::Definitions.dup
    definitions.define_singleton_method(:constant) { |name| scope.const_get(name, false) }
    check = -> { definitions.running("RSpec::Expectations::Syntax#expect@0", @file, source, @dir) }
    assert_equal ["active", nil], check.call
    scope.const_get("RSpec::Matchers").prepend(Module.new { def expect(value) = super })
    assert_equal "displaced", check.call.first
  end

  def test_the_def_the_owner_answers_with_is_active
    assert_equal ["active", nil], running("DefinitionsProbe::Sheet#fold@0")
    assert_equal ["active", nil], running("DefinitionsProbe::Sheet#crease@1")
    assert_equal ["active", nil], running("DefinitionsProbe::Sheet::<<self#ruled@0")
    assert_equal ["active", nil], running("DefinitionsProbe::Folding#halve@0")
  end

  # Active Support's class_methods evaluates its block in a module of the
  # name, so the def is that module's, and the key names the concern.
  def test_a_def_in_a_class_methods_block_is_active
    sheet = "module DefinitionsProbeConcern\n  extend ActiveSupport::Concern\n\n  class_methods do\n    def shade = :gray\n  end\nend\n"
    Dir.mktmpdir do |dir|
      path = File.join(File.realpath(dir), "concern.rb")
      File.write(path, sheet)
      made = Module.new
      made.const_set(:ClassMethods, Module.new { module_eval("def shade = :gray\n", path, 5) })
      Object.const_set(:DefinitionsProbeConcern, made)
      assert_equal "active", Sigfactory::Definitions.running("DefinitionsProbeConcern#shade@0", path, sheet, dir).first
      made.const_get(:ClassMethods).module_eval("def shade = :black", "elsewhere.rb", 1)
      assert_equal "displaced", Sigfactory::Definitions.running("DefinitionsProbeConcern#shade@0", path, sheet, dir).first
    end
  ensure
    Object.send(:remove_const, :DefinitionsProbeConcern) if Object.const_defined?(:DefinitionsProbeConcern)
  end

  def test_a_def_in_the_block_of_a_made_class_is_that_classs
    file = File.join(@dir, "made.rb")
    File.write(file, MADE)
    load file
    running = ->(key) { Sigfactory::Definitions.running(key, file, MADE, @dir) }
    assert_equal ["active", nil], running.("DefinitionsProbe#deep@0")
    assert_equal "displaced", running.("DefinitionsProbe#flat@0").first
  end

  def test_ownership_is_independent_of_module_hooks
    sheet = DefinitionsProbe::Sheet
    initial = sheet.instance_method(:fold)
    sheet.define_method(:fold) { |_| :changed }
    sheet.define_singleton_method(:instance_method) { |_| initial }
    assert_equal :changed, sheet.new.fold(1)
    assert_equal "displaced", running("DefinitionsProbe::Sheet#fold@0").first

    child = Class.new(sheet)
    wrapper = Module.new { def fold(_) = :wrapper }
    def wrapper.equal?(_) = true
    child.prepend(wrapper)
    assert_nil Sigfactory::Definitions.own_method(child, :fold)
    assert_equal sheet, Sigfactory::Definitions.answered(child, :fold, sheet).owner
  end

  def test_a_private_target_cannot_claim_public_visibility
    sheet = DefinitionsProbe::Sheet
    sheet.send(:private, :fold)
    def sheet.public_method_defined?(_) = true
    assert_nil Sigfactory::Definitions.public_target(sheet, :fold)
  end

  def test_an_earlier_def_of_the_name_in_the_file_does_not_run
    assert_equal ["displaced", "DefinitionsProbe::Sheet#crease@1 answers"], running("DefinitionsProbe::Sheet#crease@0")
  end

  def test_a_prepended_module_answers_first
    assert_equal ["displaced", "DefinitionsProbe::Loud is prepended and answers first"], running("DefinitionsProbe::Sheet#tear@0")
  end

  # The answer goes into the facts, which must be the same on each boot.
  def test_a_prepended_module_with_no_name_puts_no_address_in_the_answer
    DefinitionsProbe::Sheet.singleton_class.prepend(Module.new { def blank = super })
    assert_equal ["displaced", "a module with no name is prepended and answers first"], running("DefinitionsProbe::Sheet.blank@0")
  end

  def test_a_def_of_another_file_is_named_from_the_apps_folder
    assert_equal ["displaced", "defined again in other.rb"], running("DefinitionsProbe::Sheet#press@0")
  end

  def test_a_name_the_owner_no_longer_answers_is_displaced
    assert_equal ["displaced", "DefinitionsProbe::Sheet does not answer the name"], running("DefinitionsProbe::Sheet#roll@0")
  end

  def test_an_owner_the_app_cannot_load_is_unloaded
    assert_equal ["unloaded", "the app cannot load DefinitionsProbe::Scroll"], running("DefinitionsProbe::Scroll#fold@0")
  end

  def test_a_key_that_names_no_owner_is_unsettled
    assert_equal ["unsettled", "the nesting names no class or module"], running("<<self#fold@0")
    assert_equal ["unsettled", "DefinitionsProbe::Card does not define the name itself"], running("DefinitionsProbe::Card#fold@0")
  end

  def typed(owner, name)
    File.write(File.join(@dir, "ahead.rb"), AHEAD)
    load File.join(@dir, "ahead.rb") unless DefinitionsProbe.const_defined?(:Board)
    Sigfactory::Definitions.typed([{ "owner" => "DefinitionsProbe::#{owner}", "name" => name }], @dir).fetch(0).except(:owner, :name)
  end

  def test_ahead_does_not_dispatch_to_the_modules_it_checks
    base = Class.new { def sample = :base }
    child = Class.new(base)
    layer = Module.new { def sample = :other }
    child.prepend(layer)
    child.define_singleton_method(:instance_method) { |name| base.instance_method(name) }
    def layer.equal?(_) = true
    def layer.hash = raise("called hash")
    def layer.singleton_class? = raise("called singleton_class?")
    def layer.is_a?(_) = raise("called is_a?")
    assert_equal :other, child.new.sample
    assert_equal [{ name: nil, kind: "module" }], Sigfactory::Definitions.ahead(base, :sample)
  end

  def test_a_method_a_contract_types_is_named_by_its_file
    assert_equal({ state: "defined", gem: nil, path: "sheet.rb", defined_as: "def", defined_by: nil, reads: nil, ahead: [] }, typed("Sheet", "crease"))
    # A reader that a call defines is named by the digest of that call.
    weight = typed("Sheet", "weight")
    call = Prism.parse(AHEAD).value.statements.body.first.body.body.last
    assert_equal({ state: "defined", gem: nil, path: "ahead.rb", defined_as: "statement", defined_by: Sigfactory::TreeDigest.of(call, Encoding::UTF_8), reads: "@weight", ahead: [] }, weight)
    assert_equal({ state: "defined", gem: nil, path: "sheet.rb", defined_as: "def", defined_by: nil, reads: nil, ahead: [] }, typed("Folding", "halve"))
    found = Sigfactory::Definitions.typed([{ "owner" => "Minitest::Test", "name" => "run" }], @dir).fetch(0)
    assert_equal ["Minitest::Test", "run", "defined", "minitest", "lib/minitest/test.rb"], found.values_at(:owner, :name, :state, :gem, :path)
  end

  # A library that makes a method when one of its defs runs, as Devise's
  # define_helpers does for each mapping with class_eval and __FILE__ and
  # __LINE__: Ruby names a line inside that def, and the answer names the
  # def by its key.
  MAKER = <<~'RUBY'
    module DefinitionsProbe
      module Desk
        def self.seat(name)
          class_eval <<-METHODS, __FILE__, __LINE__ + 1
            def current_#{name}
              @current_#{name} ||= name
            end
          METHODS
          define_method("#{name}_seated?") { !!public_send("current_#{name}") }
        end

        seat(:clerk)
      end
    end
  RUBY

  def test_a_method_a_def_of_the_library_makes_is_named_by_that_def
    File.write(File.join(@dir, "desk.rb"), MAKER)
    load File.join(@dir, "desk.rb")
    asked = [{ "owner" => "DefinitionsProbe::Desk", "name" => "current_clerk" }, { "owner" => "DefinitionsProbe::Desk", "name" => "clerk_seated?" }]
    made = { state: "defined", gem: nil, path: "desk.rb", defined_as: "generated", defined_by: "DefinitionsProbe::Desk.seat@0", reads: nil, ahead: [] }
    assert_equal [made, made], Sigfactory::Definitions.typed(asked, @dir).map { _1.except(:owner, :name) }
    # The same method written as a def of its own is a def.
    assert_equal "def", typed("Sheet", "fold").fetch(:defined_as)
  end

  # A library that makes many methods from one text, as Action View makes
  # the elements of its tag builder, leaves no line that shows one. Ruby's
  # own code of the method says what it returns.
  BATCH = <<~'RUBY'
    module DefinitionsProbe
      class Press
        def self.batch(codes) = class_eval(codes.join("\n"), __FILE__, 1)
        batch([
          "def card(text = nil, wide: true, **rest, &block) = print_out(:card, text, wide, rest, &block)",
          "def note(text = nil, &block)\nif text || block\nprint_out(:note, text, &block)\nelse\nprint_blank(:note)\nend\nend",
          "def plain(text) = text",
          "def added(text) = print_out(text) + text",
          "def kept(text) = @kept = print_out(text)",
          "def perhaps(text)\nprint_out(text) if text\nend",
          "def other(text) = print_back(text)",
          "def elsewhere(text) = Press.new.print_out(text)",
          "def early(text)\nreturn text if text\nprint_out(text)\nend",
          "def saved(text)\nprint_out(text)\nrescue ArgumentError\ntext\nend",
          "def in_a_block(text) = [1].each { print_out(text) }",
          "def around(text) = yield(print_out(text))"
        ])
        private
          def print_out(*) = :sheet
          def print_blank(*) = :blank
          def print_back(*) = :back
      end
    end
  RUBY

  def test_a_method_of_a_batch_is_known_by_its_compiled_code
    File.write(File.join(@dir, "press.rb"), BATCH)
    load File.join(@dir, "press.rb")
    names = %w[card note plain added kept perhaps other elsewhere early saved in_a_block around]
    kinds = lambda do |calls|
      asked = names.map { { "owner" => "DefinitionsProbe::Press", "name" => _1, "compiled" => calls }.compact }
      Sigfactory::Definitions.typed(asked, @dir).to_h { [_1.fetch(:name), _1.fetch(:defined_as)] }
    end
    assert_equal %w[card note], kinds.(%w[print_out print_blank]).select { _2 == "batch" }.keys
    assert_equal %w[card], kinds.(%w[print_out]).select { _2 == "batch" }.keys
    assert_empty(kinds.(nil).select { _2 == "batch" })
  end

  # A loop of a class body that gives each name to class_eval with a
  # heredoc: Ruby names a line of the string, on which no statement starts,
  # and the answer names the loop. A line of the file that the string only
  # says it stands on names none.
  def test_a_method_a_loop_of_strings_makes_is_named_by_the_loop
    loop_of = <<~'RUBY'.chomp
      %w[wide tall].each do |name|
        class_eval <<-METHOD, __FILE__, __LINE__ + 1
          def #{name}
            1
          end
        METHOD
      end
    RUBY
    File.write(File.join(@dir, "frame.rb"), <<~RUBY)
      class DefinitionsProbe::Frame
        #{loop_of.gsub("\n", "\n  ")}

        def deep
          3
        end
        class_eval "def thin = 2", __FILE__, #{loop_of.lines.size + 5}
      end
    RUBY
    load File.join(@dir, "frame.rb")
    statement = Prism.parse_file(File.join(@dir, "frame.rb")).value.statements.body.first.body.body.first
    digest = Sigfactory::TreeDigest.of(statement, Encoding::UTF_8)
    wide, tall, thin = Sigfactory::Definitions.typed(%w[wide tall thin].map { { "owner" => "DefinitionsProbe::Frame", "name" => _1 } }, @dir)
    [wide, tall].each { assert_equal ["defined", "statement", digest], _1.values_at(:state, :defined_as, :defined_by) }
    refute_equal "statement", thin.fetch(:defined_as)
  end

  # Who runs, wherever it is defined: Ruby, or the def ahead of it, under
  # the name that def was written with.
  def test_who_answers_a_method_is_ruby_or_the_def_ahead
    File.write(File.join(@dir, "clock.rb"), <<~RUBY)
      class DefinitionsProbe::Clock < Time
        def hour = 25
        def self.utc(*) = nil
      end
      DefinitionsProbe::Clock.prepend(Module.new { def min = 61 })
    RUBY
    load File.join(@dir, "clock.rb")
    answers = lambda do |owner, name|
      found = Sigfactory::Definitions.answering([{ "owner" => owner, "name" => name }], @dir).fetch(0)
      assert_equal [owner, name, nil, []], found.values_at(:owner, :name, :reads, :ahead)
      found.values_at(:state, :defined_as, :defined_by, :path)
    end
    assert_equal ["defined", "ruby", "Time#hour", nil], answers.("Time", "hour")
    assert_equal ["defined", "ruby", "Comparable#<", nil], answers.("Time", "<")
    assert_equal ["defined", "ruby", "Time#min", nil], answers.("Time", "min")
    assert_equal ["defined", "ruby", "Time::<<self#utc", nil], answers.("Time::<<self", "utc")
    assert_equal ["defined", "library", "DefinitionsProbe::Clock#hour", "clock.rb"], answers.("DefinitionsProbe::Clock", "hour")
    assert_equal ["defined", "library", "DefinitionsProbe::Clock::<<self#utc", "clock.rb"], answers.("DefinitionsProbe::Clock::<<self", "utc")
    assert_equal ["defined", "library", "a module with no name#min", "clock.rb"], answers.("DefinitionsProbe::Clock", "min")
    assert_equal ["defined", "library", "DefinitionsProbe::Loud#tear", "other.rb"], answers.("DefinitionsProbe::Sheet", "tear")
    assert_equal ["absent", "library", nil, nil], answers.("Time", "fold")
    assert_equal ["unloaded", "library", nil, nil], answers.("DefinitionsProbe::Nowhere", "fold")
  end

  # A body of Ruby's own under another name, and a block that Ruby gives no
  # line, name no file, as Ruby's own method does. Only the same answer of
  # a Ruby that loaded nothing else is Ruby's own. The replacements run in
  # a process of their own, since this one tells the time.
  def test_a_body_of_rubys_own_under_another_name_is_not_rubys_own
    script = <<~'RUBY'
      require "json"
      require "sigfactory/definitions"
      class Time
        alias_method :hour, :zone
        define_method(:min, instance_method(:zone))
        define_method(:sec, &:zone)
        define_method(:day, &5.method(:succ))
        define_method(:tone, &:zone)
        alias_method :month, :tone
        alias_method :early?, :<
        singleton_class.alias_method :utc, :now
      end
      asked = %w[hour min sec day month year iso8601 early?].map { { "owner" => "Time", "name" => _1 } } + [{ "owner" => "Time::<<self", "name" => "utc" }]
      puts JSON.generate(Sigfactory::Definitions.answering(asked, Dir.pwd).to_h { [_1[:name], _1.values_at(:defined_as, :defined_by)] })
    RUBY
    said, status = Open3.capture2(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-e", script)
    assert_predicate status, :success?
    assert_equal({ "hour" => ["library", "Time#zone"], "min" => ["library", "Time#zone"],
                   "sec" => ["library", "a block that Time#sec runs"], "day" => ["library", "a block that Time#day runs"], "month" => ["library", "a block that Time#tone runs"],
                   "year" => ["ruby", "Time#year"], "iso8601" => ["ruby", "Time#xmlschema"], "early?" => ["compiled", "Time#<"], "utc" => ["library", "Time::<<self#now"] }, JSON.parse(said))
  end

  # One statement can make many methods, and one def that defines methods
  # as well. A method that other code gave another's name is not the one
  # that the statement made under it.
  def test_a_made_method_under_another_name_is_not_the_one_the_statement_made
    File.write(File.join(@dir, "shelf.rb"), <<~RUBY)
      class DefinitionsProbe::Shelf
        %w[left right].each { |side| define_method(side) { side } }
        def self.board(name) = class_eval("def \#{name} = 1", __FILE__, __LINE__)
        board :upper
        board :lower
      end
    RUBY
    load File.join(@dir, "shelf.rb")
    kinds = -> { Sigfactory::Definitions.typed(%w[left right upper lower].map { { "owner" => "DefinitionsProbe::Shelf", "name" => _1 } }, @dir).map { _1.fetch(:defined_as) } }
    assert_equal %w[statement statement generated generated], kinds.()
    DefinitionsProbe::Shelf.class_eval do
      alias_method :left, :right
      alias_method :upper, :lower
    end
    assert_equal %w[unread statement unread generated], kinds.()
  end

  # Ruby names the line of the def for every other name of it. The one
  # `alias` of the file that gives the name is what defines it. An
  # alias_method, two aliases of the name, and an alias of another def
  # show no such statement.
  def test_an_alias_is_named_by_its_statement
    source = <<~RUBY
      module DefinitionsProbe
        class Drawer
          def pull = 1
          alias open pull
          alias_method :slide, :pull
          def push = 2
          alias shut push
          alias shut pull
        end
        class Tray
          def push = 3
          alias shut push
        end
      end
    RUBY
    File.write(File.join(@dir, "drawer.rb"), source)
    load File.join(@dir, "drawer.rb")
    statement = Prism.parse("alias open pull").value.statements.body.first
    digest = Sigfactory::TreeDigest.of(statement, Encoding::UTF_8)
    asked = %w[pull open slide].map { { "owner" => "DefinitionsProbe::Drawer", "name" => _1 } } + [{ "owner" => "DefinitionsProbe::Tray", "name" => "shut" }]
    pull, open, slide, shut = Sigfactory::Definitions.typed(asked, @dir)
    assert_equal ["def", nil], pull.values_at(:defined_as, :defined_by)
    assert_equal ["statement", digest], open.values_at(:defined_as, :defined_by)
    refute_equal "statement", slide.fetch(:defined_as)
    refute_equal "statement", shut.fetch(:defined_as)
  end

  def test_what_answers_the_name_ahead_of_the_owner_is_listed
    assert_equal({ state: "defined", gem: nil, path: "sheet.rb", defined_as: "def", defined_by: nil, reads: nil, ahead: [{ name: "DefinitionsProbe::Card", kind: "class" }] }, typed("Sheet", "fold"))
    # A module prepended to the owner and one included in a subclass
    # both stand before the owner's own def. Each says the classes it
    # answers in, and Sheet among them, as a Sheet may be a Board.
    assert_equal [
      { name: "DefinitionsProbe::Loud", kind: "module", within: %w[DefinitionsProbe::Card DefinitionsProbe::Scrap DefinitionsProbe::Sheet] },
      { name: "DefinitionsProbe::Thick", kind: "module", within: %w[DefinitionsProbe::Board DefinitionsProbe::Sheet] }
    ], typed("Sheet", "tear").fetch(:ahead)
    # A class that removed the name answers with nothing.
    assert_equal({ state: "defined", gem: nil, path: "other.rb", defined_as: "def", defined_by: nil, reads: nil, ahead: [{ name: "DefinitionsProbe::Scrap", kind: "class" }] }, typed("Sheet", "press"))
  end

  def test_one_with_no_name_is_listed_by_its_kind
    card = DefinitionsProbe::Card.new
    card.singleton_class.define_method(:halve) { 2 }
    assert_equal [{ name: nil, kind: "singleton" }], typed("Folding", "halve").fetch(:ahead)
    DefinitionsProbe::Card.prepend(Module.new { def halve = 3 })
    assert_equal [{ name: nil, kind: "module", within: ["DefinitionsProbe::Card"] }, { name: nil, kind: "singleton" }], typed("Folding", "halve").fetch(:ahead)
    assert card
  end

  # A module that a class with no name mixes in may answer in any class, so
  # the row does not say where.
  def test_a_module_in_a_class_with_no_name_says_no_place
    assert_equal [], typed("Sheet", "crease").fetch(:ahead)
    unnamed = Class.new(DefinitionsProbe::Board)
    unnamed.include(DefinitionsProbe.const_set(:Heavy, Module.new { def crease = 4 }))
    assert_equal [{ name: "DefinitionsProbe::Heavy", kind: "module" }], typed("Sheet", "crease").fetch(:ahead)
    assert unnamed
  ensure
    # The class stays, so the module gives the name up for the other tests.
    DefinitionsProbe::Heavy.remove_method(:crease)
  end

  def test_a_constructor_outside_the_app_or_under_another_name_is_not_rubys_new
    script = <<~'RUBY'
      require "sigfactory/definitions"
      class HeaderMap < Hash; end
      asked = [{ "owner" => "HeaderMap::<<self", "name" => "new", "answered_by" => "Class" }]
      check = -> { puts Sigfactory::Definitions.typed(asked, Dir.pwd).first.fetch(:state) }
      check.call
      def Hash.new(*args, **kw, &block)
        self == HeaderMap ? {} : super
      end
      puts HeaderMap.new.class
      check.call
      Hash.singleton_class.alias_method(:new, :name)
      puts HeaderMap.new.class
      check.call
    RUBY
    said, status = Open3.capture2(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-e", script)
    assert_predicate status, :success?
    assert_equal %w[defined Hash absent String absent], said.lines.map(&:strip)
  end

  # String defines a `new` of its own, which a subclass answers with, as
  # Active Support's SafeBuffer does. That is Ruby's own new and nothing
  # ahead of it, where a new of the app's on String or on the subclass is.
  def test_the_new_of_a_subclass_of_string_is_rubys_own
    label = DefinitionsProbe.const_set(:Label, Class.new(String))
    asked = [{ "owner" => "DefinitionsProbe::Label::<<self", "name" => "new", "answered_by" => "Class" }]
    assert_equal [], Sigfactory::Definitions.typed(asked, @dir).first.fetch(:ahead)
    label.define_singleton_method(:new) { |*| super() }
    assert_equal [{ name: "DefinitionsProbe::Label", kind: "singleton" }], Sigfactory::Definitions.typed(asked, @dir).first.fetch(:ahead)
  end

  def test_the_new_of_a_subclass_of_hash_is_rubys_own
    map = DefinitionsProbe.const_set(:HeaderMap, Class.new(Hash))
    asked = [{ "owner" => "DefinitionsProbe::HeaderMap::<<self", "name" => "new", "answered_by" => "Class" }]
    answer = Sigfactory::Definitions.typed(asked, @dir).first
    assert_equal "defined", answer.fetch(:state)
    assert_nil answer.fetch(:path)
    assert_equal [], answer.fetch(:ahead)
    map.define_singleton_method(:new) { |*| super() }
    assert_equal [{ name: "DefinitionsProbe::HeaderMap", kind: "singleton" }], Sigfactory::Definitions.typed(asked, @dir).first.fetch(:ahead)
  end

  def test_an_inherited_constructor_must_be_public
    script = <<~'RUBY'
      require "sigfactory/definitions"
      class HeaderMap < Hash
        def self.method_missing(name, *args)
          name == :new ? {} : super
        end
      end
      Hash.private_class_method :new
      asked = [{ "owner" => "HeaderMap::<<self", "name" => "new", "answered_by" => "Class" }]
      puts Sigfactory::Definitions.typed(asked, Dir.pwd).first.fetch(:state)
    RUBY
    said, status = Open3.capture2(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-e", script)
    assert_predicate status, :success?
    assert_equal "absent", said.strip
  end

  # The singleton of a class or module is named by it, so the signatures
  # can say whether that one declares the method itself.
  def test_the_singleton_of_a_class_is_named_by_the_class
    stamping = DefinitionsProbe.const_set(:Stamping, Module.new { def stamp_all = 1 })
    DefinitionsProbe.const_set(:Press, Class.new { extend stamping })
    assert_equal [], typed("Stamping", "stamp_all").fetch(:ahead)
    DefinitionsProbe::Press.define_singleton_method(:stamp_all) { 2 }
    assert_equal [{ name: "DefinitionsProbe::Press", kind: "singleton" }], typed("Stamping", "stamp_all").fetch(:ahead)
  end

  # Ruby says which methods are its own readers of a variable. The same
  # name made any other way reads as no reader, the alias of a reader as
  # attr_internal leaves one reads the attribute's variable, and a method
  # written in C reads as none.
  def test_only_rubys_own_attribute_reader_reads_a_variable
    kinds = {
      "reader" => ->(c) { c.attr_reader :page },
      "internal" => ->(c) { c.attr_reader :_page; c.alias_method :page, :_page; c.remove_method :_page },
      "def" => ->(c) { c.class_eval "def page = @page", __FILE__, __LINE__ },
      "evaluated" => ->(c) { c.class_eval "def page; @page; end", __FILE__, __LINE__ },
      "defined" => ->(c) { c.define_method(:page) { @page } },
      "aliased def" => ->(c) { c.class_eval "def _page = @_page", __FILE__, __LINE__; c.alias_method :page, :_page },
      "aliased defined" => ->(c) { c.define_method(:_page) { @_page }; c.alias_method :page, :_page },
      "writer" => ->(c) { c.attr_writer :page; c.alias_method :page, :page= }
    }
    found = kinds.to_h do |kind, make|
      holder = Class.new.tap { make.(_1) }
      [kind, Sigfactory::Definitions.reads(holder.instance_method(:page))]
    end
    assert_equal({ "reader" => "@page", "internal" => "@_page", "def" => nil, "evaluated" => nil, "defined" => nil,
                   "aliased def" => nil, "aliased defined" => nil, "writer" => nil }, found)
    assert_nil Sigfactory::Definitions.reads(Struct.new(:page).instance_method(:page))
    assert_nil Sigfactory::Definitions.reads(Data.define(:page).instance_method(:page))
    assert_nil Sigfactory::Definitions.reads(String.instance_method(:size))
    assert_nil Sigfactory::Definitions.reads(Class.new(String) { alias_method :page, :size }.instance_method(:page))
  end

  def test_a_name_the_owner_does_not_define_itself_is_absent
    assert_equal({ state: "absent", gem: nil, path: nil, defined_as: "none", defined_by: nil, reads: nil, ahead: [] }, typed("Card", "crease"))
    assert_equal({ state: "absent", gem: nil, path: nil, defined_as: "none", defined_by: nil, reads: nil, ahead: [] }, typed("Sheet", "blank"))
    assert_equal({ state: "absent", gem: nil, path: nil, defined_as: "none", defined_by: nil, reads: nil, ahead: [] }, typed("Sheet", "roll"))
    assert_equal({ state: "unloaded", gem: nil, path: nil, defined_as: "none", defined_by: nil, reads: nil, ahead: [] }, typed("Scroll", "fold"))
  end

  def test_each_asked_method_gets_one_answer_with_the_digest_of_the_file
    spec = Struct.new(:full_gem_path, :version).new(@dir, Gem::Version.new("1.2.0"))
    asked = [{ "gem" => "paper", "path" => "sheet.rb", "keys" => ["DefinitionsProbe::Sheet#fold@0", "DefinitionsProbe::Sheet#fly@0", "DefinitionsProbe::Sheet#stamp@0"] },
             { "gem" => "paper", "path" => "roll.rb", "keys" => ["Roll#cut@0"] },
             { "gem" => "ink", "path" => "ink.rb", "keys" => ["Ink#mix@0"] }]
    fold = Sigfactory::Bodies.of(SHEET).find { _1.key == "DefinitionsProbe::Sheet#fold@0" }.digest
    stamp = Sigfactory::Bodies.of(SHEET).find { _1.key == "DefinitionsProbe::Sheet#stamp@0" }.digest
    answers = Sigfactory::Definitions.read(asked, @dir, { "paper" => spec })
    assert_equal [
      { gem: "paper", version: "1.2.0", path: "sheet.rb", key: "DefinitionsProbe::Sheet#fold@0", digest: fold, state: "active", detail: nil },
      { gem: "paper", version: "1.2.0", path: "sheet.rb", key: "DefinitionsProbe::Sheet#fly@0", digest: nil, state: "unwritten", detail: "the file has no such def" },
      { gem: "paper", version: "1.2.0", path: "sheet.rb", key: "DefinitionsProbe::Sheet#stamp@0", digest: stamp, state: "active", detail: nil },
      { gem: "paper", version: "1.2.0", path: "roll.rb", key: "Roll#cut@0", digest: nil, state: "unwritten", detail: "the gem has no such file" },
      { gem: "ink", version: nil, path: "ink.rb", key: "Ink#mix@0", digest: nil, state: "missing", detail: "the bundle has no such gem" }
    ], answers
  end

  def test_an_owner_the_app_holds_without_the_gem_is_no_missing_gem
    answer = Sigfactory::Definitions.read([{ "gem" => "ink", "path" => "ink.rb", "keys" => ["Comparable#clamp@0"] }], @dir, {}).first
    assert_equal ["displaced", "the bundle has no such gem, and the app defines Comparable without it"], answer.values_at(:state, :detail)
  end
end
