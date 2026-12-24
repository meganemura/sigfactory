# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/reflect"

# What Reflect decides from where a class is defined, without a booted app.
class ReflectTest < Minitest::Test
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

  # Another handler, or a lease that may hold no connection, leaves the
  # adapter unsettled. A read of either does not.
  def test_a_text_that_changes_the_lease_settles_no_adapter
    ["with_connection(prevent_permanent_checkout: true) { }", "pool.send(:connection_lease)", "ActiveRecord::DatabaseConfigurations.register_db_config_handler { }",
     "ActiveRecord::Base.connection_handler = given", "pool.instance_variable_set(:@pinned_connection, 7)", "pool.db_config.instance_variable_set(:@adapter_class, given)"].each do |text|
      assert_match Sigfactory::Reflect::Connections::ANOTHER_LEASE, text
    end
    ["with_connection { _1 }", "ActiveRecord::Base.configurations.configs_for", "base.configurations == other", "connection_handler.clear_all_connections!"].each do |text|
      refute_match Sigfactory::Reflect::Connections::ANOTHER_LEASE, text
    end
  end

  # Active Record builds each configuration of a Hash itself, and takes an
  # Array of the app's own objects as it is, so a value is one of the two
  # that hold no such object, or the adapter is unsettled.
  def test_other_configurations_are_a_hash_or_those_from_before
    kept = "@before = ActiveRecord::Base.configurations\n"
    back = "ActiveRecord::Base.configurations = @before\n"
    [["ActiveRecord::Base.configurations = { \"test\" => { \"primary\" => config.configuration_hash } }"], ["ActiveRecord::Base.configurations = { **given }"], [kept + back],
     [kept + back, "@after = 7"], [kept + back, "one.instance_variable_set(:@after, 7)"], ["ActiveRecord::Base.configurations == given"], ["ActiveRecord::Base.configurations.configs_for(env_name: \"test\")"], ["Legacy.establish_connection(ENV[\"LEGACY_URL\"])"]].each do |texts|
      assert texts.all? { Sigfactory::Reflect::Connections.plain_configurations?(_1, texts) }, texts.inspect
    end
    [["ActiveRecord::Base.configurations = given"], ["ActiveRecord::Base.configurations = [given]"], ["ActiveRecord::Base.configurations ||= given"],
     ["ActiveRecord::Base.configurations, other = given"], ["ActiveRecord::Base.send(:configurations=, given)"], ["ActiveRecord::Base.send(\"configurations=\", given)"], ["ActiveRecord::Base.send(\"\\x63onfigurations=\", given)"],
     [back], ["#{kept}@before = given\n#{back}"], ["#{kept}@before ||= given\n#{back}"], ["#{kept}@before, other = given\n#{back}"], ["@before = Mine.configurations\n#{back}"],
     [kept + back, "attr_writer :before"], [kept + back, "before = 7"], [kept + back, "@before = [Mine.new]"], [kept + back, "instance_variable_set(name, 7)"], [kept + back, "one.instance_variable_set(:@before, 7)"], [kept + back, "one.send(:instance_variable_set, *given)"], [kept + back, "one.instance_variable_set(:\"@#{name}\", 7)"], ["ActiveRecord::Base.configurations = ("], ["ActiveRecord::Base.configurations.configurations << given"], ["held = ActiveRecord::Base.configurations\nheld.configurations << given"]].each do |texts|
      refute texts.all? { Sigfactory::Reflect::Connections.plain_configurations?(_1, texts) }, texts.inspect
    end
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
