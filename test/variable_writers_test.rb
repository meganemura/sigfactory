# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# A shipped type of a reader, such as `errors`, stands on the variable that
# the library keeps the value in. A write of that variable in the app's code
# takes the type away unless the text shows that it lands on another object.
# Each test hands Workspace#written_variables one text, and asks which of four
# variables it counts: one of a module that models mix in (`errors`), one of a
# controller (`request`), and two of a class's or a module's own object
# (`Time.zone`, `Rails.application`).
class VariableWritersTest < Minitest::Test
  VARIABLES = { "@errors" => :errors, "@_request" => :request, "@zone_default" => :zone, "@application" => :application }.freeze
  ALL = VARIABLES.values.freeze

  # The classes that the signatures of Ruby declare, as a run of the command
  # hands them over.
  Declared = Struct.new(:names) { def library?(name) = names.include?(name) }

  # The variables that code with VAR in it counts as written, one at a time.
  def counted(code, path: "app/models/shift.rb")
    VARIABLES.filter_map do |variable, name|
      Dir.mktmpdir do |root|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, code.gsub("VAR", variable))
        checked = path.start_with?("app/") ? [path] : []
        written = Sigfactory::Workspace.new(root).send(:written_variables, checked, Shop.facts, Declared.new(%w[Object Hash Module Class]))
        name if written.key?(variable)
      end
    end
  end

  def write(opening) = "#{opening}\n  def shift(value) = VAR = value\nend\n"

  def test_record_negation_needs_the_builtin_operator
    flags = ["class Flag; def ! = :other; end", "class Flag; def ! = nil; end",
             "class Flag; define_method(:!) { :other }; end", "class Flag; def !@ = :other; end"]
    regular = ["class Flag; def value = !false; end", "class Flag; def positive? = true; end"]
    (flags + regular).each do |flag|
      Dir.mktmpdir do |root|
        text = "class SpecialCustomer < Customer; #{flag}; def new_record? = Flag.new; end"
        assert Prism.parse(text).success?, text
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/models/special_customer.rb" => text }, Shop.facts)
        %w[persisted? previously_persisted?].each do |name|
          assert_equal flags.include?(flag), written.key?("ActiveRecord::Persistence##{name} calls !"), flag
        end
      end
    end
  end

  def test_a_class_that_every_object_descends_from_writes_on_all_of_them
    %w[Object ::Object BasicObject].each { |name| assert_equal ALL, counted(write("class #{name}")), name }
    assert_equal ALL, counted(write("module Kernel"))
    assert_equal ALL, counted("def shift(value) = VAR = value\n")
    assert_equal ALL, counted("module Shifts\n  def shift(value) = VAR = value\nend\nclass Object\n  include Shifts\nend\n")
  end

  # Time and Rails are objects of Class and Module themselves.
  def test_a_method_of_every_class_writes_on_a_class
    %w[Module Class].each { |name| assert_empty %i[zone application] - counted(write("class #{name}")), name }
    assert_includes counted(write("class Shifts < Module")), :application
  end

  def test_a_class_method_writes_on_its_class
    assert_equal %i[zone], counted("class Time\n  def self.shift(value) = VAR = value\nend\n")
  end

  # The statement names no superclass, which says nothing of the class.
  def test_an_opened_class_of_a_library_keeps_the_librarys_line
    assert_includes counted(write("class ActionController::Base")), :request
    assert_includes counted(write("class ActionController::Metal")), :request
    assert_includes counted(write("module ActionController\n  class Metal")  + "end\n"), :request
    assert_includes counted(write("class ActiveRecord::Base")), :errors
    assert_equal ALL, counted(write("class Hash"))
  end

  # Reflect is not asked about a file that the check leaves out.
  def test_a_class_with_no_superclass_outside_the_check_may_be_anyones
    assert_equal ALL, counted(write("class ActionController::API"), path: "script/shift.rb")
    assert_equal ALL, counted(write("class ActionController::API"), path: "config/initializers/shift.rb")
  end

  def test_a_class_under_a_name_that_a_text_gives_it
    assert_includes counted("Purchase = Order\n#{write("class Purchase")}"), :errors
    assert_includes counted("Purchase, Other = Order, 1\n#{write("class Purchase")}"), :errors
    assert_includes counted("Object.const_set(:Purchase, Order)\n#{write("class Purchase")}"), :errors
    assert_includes counted("module Kept\n  Purchase = ::Order\nend\n#{write("class Kept::Purchase")}"), :errors
  end

  def test_a_class_of_the_apps_own_keeps_its_variables_to_itself
    assert_empty counted(write("class Shelf"))
    assert_empty counted(write("class Shelf < Object"))
    assert_empty counted("Row = Struct.new(:id)\nLIMIT = 3\n#{write("class Shelf")}")
    assert_empty counted("module Racks\n#{write("class Shelf")}end\n")
  end
end
