# frozen_string_literal: true

require "test_helper"
require "sigfactory/booted/lookup"
require "tmpdir"
require "open3"
require "sigfactory/reflect"

# What Reflect decides from where a class is defined, without a booted app.
class ReflectTest < Minitest::Test
  def test_a_shared_enum_method_is_known_by_its_attribute_value_and_ending
    model = Struct.new(:defined_enums).new({ "status" => { "paid" => 0 } })
    shared = Sigfactory::Reflect.shared_enum_methods(model, "status", "now_paid", "paid")
    # The names that Active Record's code generator gave this enum.
    assert_equal({ "now_paid?" => "__temp__3747164757370003?", "now_paid!" => "__temp__3747164757370003!" }, shared)
    assert_empty Sigfactory::Reflect.shared_enum_methods(model, "status", "gone", "gone")
    assert_empty Sigfactory::Reflect.shared_enum_methods(model, "kind", "paid", "paid")
  end

  def test_a_shared_enum_method_is_replaced_only_by_another_body
    Dir.mktmpdir do |dir|
      folder = File.realpath(dir)
      file = File.join(folder, "active_record", "enum.rb")
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "")
      reflect = Sigfactory::Reflect
      before = reflect.instance_variable_get(:@record_folders)
      reflect.instance_variable_set(:@record_folders, [folder])
      shared = Module.new
      shared.module_eval(<<~RUBY, file, 1)
        def __temp__3747164757370003? = true
        def __temp__3747164757370003!; true; end
        alias_method :paid?, :__temp__3747164757370003?
        alias_method :paid!, :__temp__3747164757370003!
        def update!(attributes) = true
        def save!; true; end
        def with_connection = true
      RUBY
      build = lambda do |below = []|
        model = Class.new do
          include shared
          undef_method :method_missing
        end
        model.extend(shared)
        model.define_singleton_method(:abstract_class?) { true }
        model.define_singleton_method(:reflect_on_all_associations) { [] }
        model.define_singleton_method(:defined_enums) { { "status" => { "paid" => 0 } } }
        model.define_singleton_method(:descendants) { below }
        model
      end
      enum = { attribute: "status", values: ["paid"], instance_methods: true, shared: true }
      assert_equal({}, reflect.replaced(build.call, [], [enum]))

      other = build.call
      other.alias_method(:paid!, :paid?)
      assert_equal({ "paid!" => "a module with no name" }, reflect.replaced(other, [], [enum]))

      # A body of Active Record's that nobody read is not taken.
      refute reflect.shared_enum?(build.call, enum)
      assert_equal %w[paid! paid?], reflect.replaced(build.call, [], [enum.merge(shared: false)]).keys

      saver = build.call
      saver.class_eval("def save!; 42; end", __FILE__, __LINE__)
      assert_equal({ "paid!" => "a module with no name#save!" }, reflect.replaced(build.call([saver]), [], [enum]))
      reader = build.call
      reader.class_eval("def attribute_for_database(name) = 42", __FILE__, __LINE__)
      assert_equal "a module with no name#attribute_for_database", reflect.replaced(build.call([reader]), [], [enum])["paid?"]
    ensure
      Sigfactory::Reflect.instance_variable_set(:@record_folders, before)
    end
  end

  def test_a_model_finds_its_parent_by_identity_even_when_classes_override_equality
    script = <<~'RUBY'
      require "sigfactory/reflect"
      module ActiveRecord
        class Base; end
      end
      class Product < ActiveRecord::Base; end
      middle = Class.new(Product)
      def middle.==(other) = true
      child = Class.new(middle)
      puts Sigfactory::Reflect.superclass_of(child, [Product])
      def middle.name = "Wrong"
      puts Sigfactory::Reflect.superclass_of(child, [])
      puts Sigfactory::Reflect.superclass_of(child, [middle, Product])
      def middle.==(other) = false
      unrelated = Class.new
      def unrelated.==(other) = true
      puts Sigfactory::Reflect.superclass_of(child, [unrelated, Product])
      Renamed = Product
      Object.send(:remove_const, :Product)
      class Product; end
      def Renamed.name = "Renamed"
      puts Sigfactory::Reflect.superclass_of(child, [Renamed])
      autoload :PendingModel, "not_loaded_during_model_reflection"
      def Renamed.name = "PendingModel"
      puts Sigfactory::Reflect.superclass_of(child, [Renamed])
      def Renamed.name = "Product"
      puts Sigfactory::Reflect.superclass_of(child, [Renamed])
    RUBY
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-e", script)
    assert status.success?, err
    assert_equal %w[Product ActiveRecord::Base Product Product Renamed ActiveRecord::Base ActiveRecord::Base], out.lines.map(&:chomp)
  end

  def test_a_name_in_a_reopened_test_class_waits_for_that_class
    deferred = %w[ActionDispatch::IntegrationTest ActionMailer::TestHelper]
    lookup = ->(path, *nesting) { Sigfactory::Reflect.test_reference?({ "path" => path, "nesting" => nesting }, deferred) }
    assert lookup.call("::ActionMailer::TestHelper")
    assert lookup.call("URI::Generic", "Inner", "::ActionDispatch::IntegrationTest")
    refute lookup.call("URI::Generic", "ActionDispatch")
    refute lookup.call("URI::Generic", "Other::ActionDispatch::IntegrationTest")
    refute lookup.call("ActionDispatch::IntegrationTestHelper")
  end

  module BadgeHelper; end
  module PriceHelper; end
  module GeneratedHelper; end

  def test_a_handwritten_method_keeps_the_gem_helper_in_the_view
    reader = Class.new(Sigfactory::Reflect::Namespaces) do
      def initialize(partial)
        @partial = partial
      end

      def helped = [Struct.new(:_helpers).new(GeneratedHelper)]
      def library(*) = "shop"
    end
    modules = [BadgeHelper, GeneratedHelper, PriceHelper]
    names = modules.map(&:name)
    view = lambda do |partial, declared|
      reader.new(partial).send(:view_row, "::Shop", modules, Set.new, Set.new, declared).fetch(:helpers)
    end
    assert_equal [BadgeHelper.name, PriceHelper.name], view.call(Set.new, Set.new)
    assert_equal [BadgeHelper.name, PriceHelper.name], view.call(Set[BadgeHelper.name], Set[BadgeHelper.name])
    assert_equal [BadgeHelper.name], view.call(Set[BadgeHelper.name, GeneratedHelper.name], names.to_set)
    assert_empty view.call(Set.new, names.to_set)
  end

  module TextLabel
    def label = "gold"
  end

  module NumberLabel
    def label = 57
  end

  def test_a_reopened_helper_does_not_speak_for_a_view_where_another_helper_answers
    reader = Sigfactory::Reflect::Namespaces.allocate
    def reader.helped = []
    def reader.library(*) = "shop"
    declared = Set[TextLabel.name, NumberLabel.name]
    reader.instance_variable_set(:@partial, declared)
    view = lambda do |*mods|
      chain = Module.new { include(*mods) }.ancestors
      reader.send(:view_row, "::Shop", chain, Set.new, Set.new, declared).fetch(:helpers)
    end
    text = view.call(TextLabel, NumberLabel)
    number = view.call(NumberLabel, TextLabel)
    assert_equal [TextLabel.name], text
    assert_equal [NumberLabel.name], number
    assert_empty text & number
    assert_empty view.call(TextLabel) & number
    reader.instance_variable_set(:@partial, Set[TextLabel.name])
    assert_empty view.call(NumberLabel, TextLabel)
  end

  def test_late_test_helpers_keep_the_modules_prepended_to_them
    reader = Class.new(Sigfactory::Reflect::Namespaces) do
      def initialize
        @dirs = []
        @partial = Set.new
      end

      def app_module?(*) = false
      def lookup(name) = name
      def library(*) = nil
      def defined_methods(*) = []
      def namespace(name, outside:)
        { name: name, prepends: { "Helper" => ["Assertions"], "Assertions" => ["Shared"] }.fetch(name, []) }
      end
    end.new
    names = ->(declared) { reader.outside([], declared, ["Helper"], prepends: true).map { _1.dig(:namespace, :name) } }
    assert_equal %w[Assertions Helper Shared], names.call(Set.new)
    assert_equal %w[Helper], names.call(Set["Assertions"])
  end

  def test_the_load_path_must_be_known_on_the_way_into_the_helper
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "test"))
      direct = -> { Sigfactory::Inputs.direct_test_loads?(root) }
      refute direct.call
      File.write(File.join(root, "test/test_helper.rb"), "require 'rails/test_help'")
      entry = File.join(root, "test/queries_test.rb")
      File.write(entry, "# frozen_string_literal: true\nrequire 'test_helper'\n")
      assert direct.call
      File.write(entry, "require 'application_system_test_case'")
      refute direct.call
      system = File.join(root, "test/application_system_test_case.rb")
      File.write(system, "require 'test_helper'")
      assert direct.call
      File.write(system, "require_relative 'redirect'\nrequire 'test_helper'")
      refute direct.call
      File.write(system, "require 'test_helper'")
      File.write(File.join(root, "test/other.rb"), "$:.unshift(dir)\nrequire 'test_helper'")
      refute direct.call
    end
  end

  def test_test_runner_search_paths_and_changes_after_the_helper
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "test"))
      helper = File.join(root, "test/test_helper.rb")
      preamble = "require 'rails/test_help'\n"
      File.write(helper, preamble)
      direct = -> { Sigfactory::Inputs.direct_test_loads?(root) }
      %w[lib/test_helper spec/test_helper test/support/test_helper lib/application_system_test_case
         test/rails/test_help test/active_record/testing/query_assertions support/rails/test_help].each do |feature|
        path = File.join(root, "#{feature}.rb")
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, "require 'active_support/test_case'")
        refute direct.call, feature
        File.rename(path, File.join(root, "saved.rb"))
        assert direct.call
      end
      ["undef_method :assert_no_queries", "undef assert_queries_count", "remove_method(:assert_queries_match)",
       "def assert_no_queries_match = nil", "private :assert_no_queries"].each do |change|
        File.write(helper, preamble + "class ActiveSupport::TestCase; #{change}; end\n")
        refute direct.call, change
      end
      File.write(helper, preamble)
      test = File.join(root, "test/queries_test.rb")
      File.write(test, "require 'test_helper'\nclass QueryTest < ActiveSupport::TestCase; undef_method :assert_no_queries; end")
      refute direct.call
      File.write(test, "require 'test_helper'\nassert_no_queries { 1 }")
      assert direct.call
    end
  end

  def test_query_assertions_require_an_unambiguous_chain_of_features
    features = %w[application_system_test_case test_helper rails/test_help active_record/testing/query_assertions]
    # -Itest, -Ilib:test, -Itest:lib, or a directory put first in Ruby.
    paths = %w[test lib:test test:lib helper caller]
    paths.product(features, [false, true]).each do |path, feature, collision|
      Dir.mktmpdir do |root|
        Dir.mkdir(File.join(root, "test"))
        add = '$LOAD_PATH.unshift(File.expand_path("../extra", __dir__))' + "\n"
        helper = File.join(root, "test/test_helper.rb")
        boot = "require_relative '../config/environment'\nrequire 'rails/test_help'\n"
        File.write(helper, (path == "helper" ? add : "") + boot)
        system = feature == "application_system_test_case"
        File.write(File.join(root, "test/application_system_test_case.rb"), "require 'test_helper'\n") if system
        entry = system ? "application_system_test_case" : "test_helper"
        File.write(File.join(root, "test/query_test.rb"), (path == "caller" ? add : "") + "require '#{entry}'\n")
        if collision
          first = case path
                  when "test" then "test"
                  when "lib:test" then "lib"
                  when "test:lib" then system || feature == "test_helper" ? "lib" : "test"
                  else "extra"
                  end
          other = File.join(root, first, "#{feature}.rb")
          FileUtils.mkdir_p(File.dirname(other))
          File.write(other, "require 'active_support/test_case'\n")
        end

        direct = Sigfactory::Inputs.direct_test_loads?(root) && Sigfactory::Reflect.query_helper?(File.read(helper))
        assert_equal !collision && !%w[helper caller].include?(path), direct, [path, feature, collision].inspect
      end
    end
  end

  def test_late_changes_to_query_assertions_in_support_files
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "test"))
      helper = File.join(root, "test/test_helper.rb")
      direct = -> { Sigfactory::Inputs.direct_test_loads?(root) }
      changes = ["undef_method :assert_no_queries", "undef assert_queries_count", "def assert_no_queries = 1",
                 "private :assert_queries_match", "alias_method :assert_no_queries, :other",
                 "alias assert_no_queries other", "define_method('assert_no_queries_match') {}", "protected :assert_no_queries",
                 "remove_method(:assert_queries_count)", "undef_method name"]
      %w[lib app support test spec].each do |folder|
        path = File.join(root, folder, "test_support.rb")
        FileUtils.mkdir_p(File.dirname(path))
        File.write(helper, "require 'rails/test_help'\nrequire_relative '../#{folder}/test_support'\n")
        changes.each do |change|
          File.write(path, "class ActiveSupport::TestCase; #{change}; end\n")
          refute direct.call, [folder, change].inspect
        end
        File.write(path, "class QueryTest < ActiveSupport::TestCase\n  def probe = assert_no_queries { 1 }\nend\n")
        assert direct.call, folder
      end
    end
  end

  def test_query_assertions_require_a_known_helper_preamble
    preamble = "ENV[\"RAILS_ENV\"] ||= \"test\"\nrequire_relative \"../config/environment\"\n"
    helper = "require \"rails/test_help\"\n"
    reads = ->(text) { Sigfactory::Reflect.query_helper?(text) }
    assert reads.call("# frozen_string_literal: true\n#{preamble}\n#{helper}class Later; end")
    assert reads.call((preamble + helper).tr('"', "'"))
    ['$LOAD_PATH.unshift(dir)', '$: << dir', '$LOADED_FEATURES.clear', 'require_relative "setup"', 'redirect_requires'].each do |before|
      refute reads.call("#{preamble}#{before}\n#{helper}"), before
    end
    refute reads.call("if false\n#{preamble}#{helper}end")
  end

  def test_the_query_helper_must_be_the_one_rails_would_require
    Dir.mktmpdir do |dir|
      feature = "example_queries"
      path = File.join(dir, "#{feature}.rb")
      Dir.mkdir(File.join(dir, "other"))
      shadow = File.join(dir, "other", "#{feature}.rb")
      File.write(path, "")
      File.write(shadow, "")
      begin
        $LOAD_PATH.unshift(dir)
        assert Sigfactory::Reflect.fixture_feature?(feature, path)
        $LOAD_PATH.unshift(File.dirname(shadow))
        refute Sigfactory::Reflect.fixture_feature?(feature, path)
        $LOAD_PATH.delete(File.dirname(shadow))
        $LOADED_FEATURES << shadow
        refute Sigfactory::Reflect.fixture_feature?(feature, path)
      ensure
        $LOAD_PATH.delete(dir)
        $LOAD_PATH.delete(File.dirname(shadow))
        $LOADED_FEATURES.delete(shadow)
      end
    end
  end

  class Product; end
  class Item < Class.new(Class.new(Product)); end
  class CustomType; end

  # A library module whose own `name` is not Module's, as REXML::Functions
  # has for the XPath function of that name: it takes an argument and
  # raises outside a query.
  module Lookup
    def self.name(node) = node.fetch(:name)
  end

  class Catalog
    include Lookup
    include Comparable
  end

  SENTINEL = BasicObject.new

  Hook = Struct.new(:name, :kind, :filter, :if, :unless) do
    def initialize(name, kind, filter, ifs = [], unlesses = [])
      super
      @if = ifs
      @unless = unlesses
    end
  end

  # What a booted controller runs by name at a time that the order of its
  # before_actions does not say. A before_action alone is told in that order.
  def test_the_actions_that_a_controller_also_runs_by_name
    klass = Class.new do
      class << self
        attr_accessor :__callbacks, :rescue_handlers, :_helper_methods, :action_methods
      end
    end
    klass.action_methods = Set["show", "first", "last", "asked", "refused", "broken", "shown", "framed", "sent"]
    klass.__callbacks = {
      process_action: [Hook.new(:process_action, :before, :first, [:asked], [:refused]), Hook.new(:process_action, :after, :last), Hook.new(:process_action, :around, -> {})],
      deliver: [Hook.new(:deliver, :before, :sent)]
    }
    klass.rescue_handlers = [["KeyError", :broken], ["IOError", -> {}]]
    klass._helper_methods = [:shown, :hidden]
    klass.instance_variable_set(:@_layout, :framed)
    assert_equal %w[asked broken framed last refused sent shown], Sigfactory::Reflect.named_methods(klass)
  end

  # Rails autoloads and loads code from any folder, so every Ruby file of
  # the app is read. The gems it carries and what tools write are not its.
  def test_the_texts_of_an_app_are_in_every_folder_of_its_own
    Dir.mktmpdir do |root|
      own = { "app/models/order.rb" => "1", "packs/billing/mover.rb" => "1", "script/move.rb" => "1", "bin/move" => "#!/usr/bin/env ruby\n1", "config.ru" => "1", "Rakefile" => "1", "engines/desk/lib/desk.rb" => "1" }
      left = { "vendor/bundle/ruby/gems/a/lib/a.rb" => "1", "node_modules/a/a.rb" => "1", "engines/desk/node_modules/a/a.rb" => "1", "tmp/a.rb" => "1", ".git/a.rb" => "1", "bin/go" => "#!/bin/sh\n", "README" => "1" }
      own.merge(left).each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
      end
      File.symlink(root, File.join(root, "app/again"))
      assert_equal own.keys.sort, Sigfactory::Reflect::Subclasses.ruby_files(root).map { _1.delete_prefix("#{root}/") }.sort
    end
  end

  def test_a_comment_is_no_code
    assert_equal "a = 1 \nb = \"# 2\" \n", Sigfactory::Reflect::Subclasses.code("a = 1 # one é\nb = \"# 2\" # two\n")
    assert_equal "a = ( # one", Sigfactory::Reflect::Subclasses.code("a = ( # one")
  end

  # A subclass may leave out what the library's class sets when it is made.
  def test_a_text_that_may_make_a_subclass
    names = %w[ActionDispatch::Response ActionController::Live::Response]
    ["class Partial < ActionDispatch::Response; end", "class Partial < Response; end", "class Partial < Live::Response; end", "Class.new(::ActionDispatch::Response) { }", "Class.new(kind)",
     "class Partial < DelegateClass(ActionDispatch::Response); end", "Class.new(held::Response)"].each do |text|
      assert Sigfactory::Reflect::Subclasses.makes?(text, names), text
    end
    ["Kind = ActionDispatch::Response", "ActionDispatch::Response.allocate", "class ActionDispatch::Response; end", "ActionDispatch.const_get(:Response)", "\"ActionDispatch::Response\".constantize",
     %q(ActionDispatch.const_get("Res\x70onse")), "ActionDispatch.const_get(\"Response\")", "make(ActionDispatch::Response)", "ActionDispatch::Response.new(make(ActionDispatch::Response))"].each do |text|
      refute Sigfactory::Reflect::Subclasses.makes?(text, names), text
      assert Sigfactory::Reflect::Subclasses.makes?(text, names, values: true), text
    end
    ["ActionDispatch::Response.new(200)", "ActionDispatch::Response.create", "class Partial < Faraday::Response; end", "Response.new(1)", "create(:story, title: \"Response\")", "Class.new { }", "Class.new(StandardError)",
     "get \"/\"\nassert_equal \"Response body\", response.body", %q(data.start_with?("\xFF"))].each do |text|
      refute Sigfactory::Reflect::Subclasses.makes?(text, names, values: true), text
    end
  end

  class Step
    def go = 1
    def other = 2
  end
  class LongStep < Step
    def go = 3
  end
  class Walk < Step
    def other = 4
  end

  # LongStep is a base of its own, so what it answers counts for none.
  def test_the_classes_below_that_answer_no_listed_method_themselves
    below = ->(*methods, bases: [Step, LongStep]) { Sigfactory::Reflect::Subclasses.below(bases, methods) }
    assert_equal %w[ReflectTest::LongStep ReflectTest::Step ReflectTest::Walk], below.(:go).sort
    assert_nil below.(:go, :other)
    assert_nil below.(:go, bases: [Step])
    assert_nil below.(:to_s, bases: [Object])
  end

  def test_answers_treats_a_basic_object_constant_as_missing
    asked = { "instance" => [], "singleton" => [], "constants" => [], "ancestors" => false }
    answers = Sigfactory::Reflect::Answers.new({ "ReflectTest::SENTINEL" => asked, "ReflectTest::SENTINEL::Nested" => asked }).read
    assert_equal({ "ReflectTest::SENTINEL" => "missing", "ReflectTest::SENTINEL::Nested" => "missing" }, answers.to_h { [_1[:name], _1[:kind]] })
  end

  def test_read_skips_anonymous_modules_and_uses_module_name_for_custom_name_methods
    reader = self.reader
    reader.define_singleton_method(:tops) { [Module.new, Lookup] }
    reader.define_singleton_method(:nested) { |_| [] }
    reader.define_singleton_method(:namespace) { |mod| { name: Sigfactory::Reflect::Namespaces::MODULE_NAME.bind_call(mod) } }
    assert_equal [{ name: "ReflectTest::Lookup" }], reader.read
    assert_nil reader.send(:library, Module.new)
  end

  # The boot loads no test, so what stands above the class that a test
  # inherits from is asked by the names the checked code writes.
  def test_lineages_of_the_library_classes_that_the_checked_code_names
    named = ->(path, *nesting) { { "path" => path, "nesting" => nesting } }
    own = [{ name: "ReflectTest::Item", superclass: "ReflectTest::Product" }]
    written = [named["::Minitest::Test"], named["Minitest::Test"], named["ReflectTest::Item"], named["ReflectTest::Lookup"], named["Comparable"], named["NoSuchClass"]]
    lineages = Sigfactory::Reflect.lineages(own, reader, written)
    assert_equal %w[Minitest::Test ReflectTest::Product], lineages.keys
    assert_equal %w[Minitest::Runnable Object BasicObject], lineages.fetch("Minitest::Test")
    # One path that means two classes says nothing of either.
    assert_empty Sigfactory::Reflect.lineages([], reader, [named["Test"], named["Test", "Minitest"]])
    assert_empty Sigfactory::Reflect.lineages([], reader, [named["Test", "Minitest"]])
  end

  # A module prepended to a class, as Reflect's own recorder is to Module,
  # that defines a method the class defines too, and one of its own.
  module Stamped
    def label = "#{super}!"

    def stamp = "stamped"
  end

  class Parcel
    prepend Stamped

    def label = "parcel"

    def weight = 1

    # Another name for a method Ruby wrote in C.
    alias_method :kind, :class
  end

  # A reader with no booted app behind it: no file is the app's.
  def reader
    reader = Sigfactory::Reflect::Namespaces.allocate
    reader.instance_variable_set(:@root, "/nowhere")
    reader.instance_variable_set(:@real, {})
    reader.instance_variable_set(:@route_extensions, [])
    reader.instance_variable_set(:@url_helpers, { "paths" => Module.new })
    reader.instance_variable_set(:@paths, Module.new)
    reader
  end

  def test_an_alias_without_a_source_can_hide_a_method_of_an_extended_module
    labels = Module.new { def label = 1 }
    plain = Class.new { extend labels }
    named = Class.new do
      extend labels
      singleton_class.alias_method :label, :name
      singleton_class.alias_method :unrelated, :name
    end
    assert_equal 1, plain.label
    assert_nil named.label
    assert_empty reader.send(:defined_methods, [plain])
    assert_equal ["label"], reader.send(:defined_methods, [named]).map { _1[:name] }
  end

  # Ruby lists what a prepended module defines among the class's own
  # methods and answers with the module's definition. The class's own is
  # the one below it, and a method of the module alone is not the class's.
  # An alias of a method written in C has no file, as that method has
  # none, and is the class's own all the same.
  def test_a_method_under_a_prepended_module_and_an_alias_of_a_c_method_are_the_classes_own
    assert_equal %w[kind label weight], reader.send(:library_methods, Parcel).map { _1[:name] }
    assert_empty reader.send(:library_methods, Comparable)
  end

  # What module_function makes: a private method for code that mixes the
  # module in, and its copy on the module itself.
  module Escape
    def json(text) = text
    module_function :json

    def self.version = 1
    def self.inside = 2
    def itself_only = 3

    private

    def inside = 4
    def hidden = 5
  end

  def test_a_private_method_counts_only_where_the_module_answers_it_by_the_same_def
    assert_equal [["itself_only", false, "public"], ["inside", true, "public"], ["json", true, "public"], ["version", true, "public"], ["json", false, "private"]],
                 reader.send(:library_methods, Escape).map { _1.values_at(:name, :singleton, :visibility) }
  end

  # A class of Ruby's own has no file, a file Ruby ships, or line 0 of
  # the command that started Ruby. A class of a gem or of this test has a
  # file of its own, and so has every class under it, whatever defines
  # that one.
  def test_a_class_of_rubys_own_is_told_from_a_librarys
    reader = self.reader
    assert_equal [], %w[String Integer Kernel Comparable Process File::Stat Set DidYouMean::Correctable].reject { reader.send(:ruby?, _1) }
    assert_equal [], %w[ReflectTest::Product ReflectTest Minitest::Test Sigfactory::Reflect].select { reader.send(:ruby?, _1) }
    assert reader.send(:shipped?, "<internal:kernel>")
    assert reader.send(:shipped?, File.join(RbConfig::CONFIG.fetch("rubylibdir"), "tempfile.rb"))
    refute reader.send(:shipped?, __FILE__)
  end

  def test_a_module_with_a_name_method_of_its_own_is_read_by_the_name_ruby_gave_it
    assert Sigfactory::Reflect.public_constant?(Lookup)
    reader = Sigfactory::Reflect::Namespaces.allocate
    assert_equal ["Comparable", "ReflectTest::Lookup"], reader.send(:direct, Catalog.ancestors - Object.ancestors - [Catalog]).sort
  end

  # A library can keep any object in a constant: a proxy that descends
  # from BasicObject answers neither is_a? nor name.
  module Shelf
    BLANK = BasicObject.new
    ALIAS = Product
    class Label; end
  end

  def test_a_constant_is_told_from_a_class_without_asking_the_value
    reader = Sigfactory::Reflect::Namespaces.allocate
    assert_nil reader.send(:named, Shelf::BLANK, "ReflectTest::Shelf::BLANK")
    assert_nil reader.send(:named, Shelf::ALIAS, "ReflectTest::Shelf::ALIAS")
    assert_same Shelf::Label, reader.send(:named, Shelf::Label, "ReflectTest::Shelf::Label")
    assert_same Lookup, reader.send(:named, Lookup, "ReflectTest::Lookup")
  end

  # A file nothing requires defines a class the booted app does not hold.
  # A name written in it still means what Ruby would find once the file is
  # loaded: the class holds no constant yet, so the ones around it and the
  # top answer.
  def test_a_name_in_a_class_the_app_has_not_loaded_means_the_one_further_out
    reader = Sigfactory::Reflect::Namespaces.allocate
    assert_equal "ReflectTest::Shelf::Label", reader.resolve("Label", ["ReflectTest::Shelf::Unloaded::Deeper", "ReflectTest::Shelf::Unloaded", "ReflectTest::Shelf"])
    assert_equal "File::Stat", reader.resolve("File::Stat", ["ReflectTest::Unloaded"])
    assert_equal "ReflectTest::Shelf", reader.resolve("Shelf::BLANK", ["ReflectTest::Unloaded", "ReflectTest"])
    assert_nil reader.resolve("Missing", ["ReflectTest::Unloaded"])
  end

  module Marked
    def self.equal? = false
  end

  class Marker
    TOKEN = 1
    attr_writer :tag

    def self.equal? = true
  end

  class MarkedItem < Marker
    include Marked
    def self.equal?(*) = raise
  end

  def test_lookup_finds_undefined_methods_despite_class_overrides
    parent = Class.new { def label = 1 }
    [:superclass, :is_a?].product([:raise, :missing, :wrong_arity, :delegate], [true, false, nil]).each do |name, action, value|
      child = Class.new(parent) { undef_method :label }
      case action
      when :raise then child.define_singleton_method(name) { |*| raise "called #{name}" }
      when :missing then child.define_singleton_method(name) { |*| value }
      when :wrong_arity then child.define_singleton_method(name) { |a, b| [a, b] }
      when :delegate then child.define_singleton_method(name) { |*args| super(*args) }
      end
      assert_includes Sigfactory::Lookup.undefined(child), "label"
      refute_includes Sigfactory::Lookup.undefined(parent), "label"
    end
  end

  def test_booted_lookup_reads_owners_and_constants_without_calling_equal
    assert_equal [["ReflectTest::Marker::TOKEN"], []], Sigfactory::Lookup.held(Marker, []).drop(1)
    assert_equal ["@tag"], Sigfactory::Lookup.writers(Marker)
    assert_includes Sigfactory::Lookup.methods(Marker), "tag="
  end

  def test_a_namespace_never_asks_the_application_which_object_it_is
    result = reader.send(:namespace, MarkedItem, outside: true)
    assert_equal "ReflectTest::Marker", result[:superclass]
    assert_equal ["ReflectTest::Marked"], result[:includes]
    assert Sigfactory::Reflect.public_constant?(Marker)
    assert Sigfactory::Reflect.public_constant?(MarkedItem)
  end

  def test_the_superclass_skips_anonymous_classes_and_stops_at_the_root
    asked = { "instance" => [], "singleton" => [], "constants" => [], "ancestors" => false }
    answers = Sigfactory::Reflect::Answers.new({ Item.name => asked, "BasicObject" => asked }).read
    assert_equal({ Item.name => Product.name, "BasicObject" => nil }, answers.to_h { [_1[:name], _1[:superclass]] })
  end

  def test_an_unknown_type_has_neither_a_declared_nor_a_builtin_mapping
    # The model answers what Rails's own does where nothing replaces its read.
    read = Struct.new(:owner).new(Struct.new(:name).new("ActiveRecord::AttributeMethods::Read"))
    model = Struct.new(:attribute_types, :attribute_method_patterns, :descendants, :read) { def instance_method(_name) = read }
                  .new({ "quantity" => CustomType.new }, [], [], read)
    column = Struct.new(:name, :null).new("quantity", false)
    left = []
    field = Sigfactory::Reflect.attribute(model, column, [], left, {})
    assert_nil field[:reads]
    assert_nil field[:writes]
    assert_equal "ReflectTest::CustomType is a type sigfactory does not know", field[:untyped]
    assert_equal [field[:untyped]], left.map { _1[:reason] }
  end

  # Rails defines the reader of a through association whose through: names
  # no association, and reading it raises, so its target stays untyped. The
  # foreign key is never asked for: it raises on such an association too.
  def test_a_through_association_that_names_no_association_is_untyped
    reflection = Object.new
    def reflection.name = :tag
    def reflection.macro = :has_one
    def reflection.options = { through: :tagings }
    def reflection.through_reflection? = true
    def reflection.through_reflection = nil
    def reflection.collection? = false
    def reflection.scope = nil
    def reflection.extensions = []
    def reflection.polymorphic? = false
    def reflection.foreign_key = raise(NoMethodError, "undefined method 'klass' for nil")
    def reflection.klass = raise(NoMethodError, "undefined method 'klass' for nil")
    left = []
    field = Sigfactory::Reflect.association(Product, reflection, [Product], left, [])
    refute field[:held]
    assert_nil field[:model]
    assert_equal [], field[:foreign_key]
    assert_equal ["it goes through tagings, which ReflectTest::Product does not define, so Rails raises when it is read"],
      left.map { _1[:reason] }
  end

  # The types of a model's attributes are RBS text. Each class one names
  # is asked about once, whether a column or an attribute with no column
  # names it, and a type that names none, such as untyped, adds nothing.
  def test_the_classes_the_attribute_types_name_are_asked_about
    models = [{ attributes: [{ reads: "::ActiveSupport::TimeWithZone?", writes: "::ActiveSupport::TimeWithZone | ::Time | nil" }, { reads: nil, writes: nil }],
                virtual_attributes: [{ reads: "::Array[::Shelf::Label]", writes: "untyped" }] },
              { attributes: [{ reads: "::Time?", writes: "bool" }], virtual_attributes: [] }]
    assert_equal %w[ActiveSupport::TimeWithZone Array Shelf::Label Time], Sigfactory::Reflect.value_classes(models)
  end

  class Row < Struct; end
  Pair = Row.new(:left, :right)
  class Named < Struct.new(:name); end

  # A gem may put a class of its own between Struct and the ones it makes.
  def test_a_class_below_struct_with_no_fields_is_no_record
    read = Sigfactory::Reflect::Namespaces.allocate
    assert_nil read.send(:record, Row)
    assert_equal %w[left right], read.send(:record, Pair)[:fields]
    assert_equal %w[name], read.send(:record, Named)[:fields]
  end

  # A model in lib/ that extends a library's namespace is the app's; one
  # under vendor/ is a gem's.
  def test_a_model_anywhere_under_the_root_but_vendor_is_the_apps
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "lib/rails_ext" => "ReflectTestLibModel", "vendor/gems/kit" => "ReflectTestVendorModel" }.each do |folder, name|
        FileUtils.mkdir_p(File.join(root, folder))
        path = File.join(root, folder, "model.rb")
        File.write(path, "class #{name}; end\n")
        load path
      end
      assert Sigfactory::Reflect.own?(ReflectTestLibModel, root)
      refute Sigfactory::Reflect.own?(ReflectTestVendorModel, root)
    ensure
      Object.send(:remove_const, :ReflectTestLibModel) if defined?(ReflectTestLibModel)
      Object.send(:remove_const, :ReflectTestVendorModel) if defined?(ReflectTestVendorModel)
    end
  end
end
