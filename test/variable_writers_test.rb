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

  def test_whole_params_replacement_is_distinct_from_a_parameter_write
    writes = ["self.params = :other", "controller.params = 42", "self.params = {}", "self.params = ActionController::Parameters.new",
              "self.send(:params=, 1)", "controller.public_send('params=', value)", "controller.method(:params=).call(other)",
              "self.params, rest = pair", "controller&.params = other", "self.with(params: other) { params }"]
    reads = ["params[:key] = 1", "params[:key] ||= 1", "params = {}", "params.permit(:key)", "params.require(:order)",
             "params.merge(x: 2)", "controller.params[:key] = :other", "controller.params == other", "params.delete(:key)", "params.clear"]
    (writes + reads).each do |code|
      assert_equal writes.include?(code), Sigfactory::Outline.calls(code, ["params="]).include?("params="), code
    end
    [writes.first, reads.first, "@_params = 7"].each do |code|
      Dir.mktmpdir do |root|
        text = "class OrdersController < ActionController::Base; def sample; #{code}; params; end; end"
        written = Sigfactory::Workspace.new(root).send(:variables_written, { "app/controllers/orders_controller.rb" => text }, Shop.facts)
        assert_equal code != reads.first, written.key?("@_params") || written.key?("params="), code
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
