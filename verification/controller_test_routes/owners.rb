# frozen_string_literal: true

# A method that has the name of a route helper, in 48 places, and a controller
# test that calls the helper after the place has done what it does. Rails runs
# the test and says the class of the value, and sigfactory is asked whether
# the test has the helper as a String. "WRONG" is a helper that is declared
# where the call gives another class.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby owners.rb FOLDER [NAMES]
#
# FOLDER is new. Each place has a route of its own, so all share one app.
require "fileutils"
require "open3"

# Name => [the file, the text with NAME for the helper, what the test does first]
PLACES = {
  "none" => [nil, "", ""],
  "plain" => ["app/models/plain_place.rb", "class PlainPlace\n  def NAME = 1\nend", ""],
  "evalblock" => ["app/models/evalblock_place.rb", "class EvalblockPlace\n  def on(test)\n    test.instance_eval do\n      def NAME = 1\n    end\n  end\nend", "EvalblockPlace.new.on(self)"],
  "classeval" => ["app/models/classeval_place.rb", "class ClassevalPlace\n  def self.on(test)\n    test.class_eval do\n      def NAME = 1\n    end\n  end\nend", "ClassevalPlace.on(self.class)"],
  "singleton" => ["app/models/singleton_place.rb", "class SingletonPlace\n  def on(test)\n    class << test\n      def NAME = 1\n    end\n  end\nend", "SingletonPlace.new.on(self)"],
  "controllereval" => ["app/models/controllereval_place.rb", "class ControllerevalPlace\n  def self.on(one)\n    one.instance_exec(1) do |given|\n      def NAME = 1\n    end\n  end\nend", "ControllerevalPlace.on(@controller)"],
  "moduleof" => ["app/models/moduleof_place.rb", "class ModuleofPlace\n  def self.made = Module.new do\n    def NAME = 1\n  end\nend", "extend(ModuleofPlace.made)"],
  "classof" => ["app/models/classof_place.rb", "class ClassofPlace\n  def self.made(above) = Class.new(above) do\n    def NAME = 1\n  end\nend", "@made = ClassofPlace.made(self.class).new(\"a\").NAME; raise(\"gave \#{@made.class}\")"],
  "inner" => ["app/models/inner_place.rb", "class InnerPlace\n  module Held\n    def NAME = 1\n  end\nend", "extend(InnerPlace::Held)"],
  "innerclass" => ["app/models/innerclass_place.rb", "class InnerclassPlace\n  class Held\n    def NAME = 1\n  end\nend", ""],
  "copied" => ["app/models/copied_place.rb", "class CopiedPlace\n  def NAME = 1\n  def self.on(test)\n    instance_methods(false).each { |name| test.define_singleton_method(name, &new.method(name)) }\n  end\nend", "CopiedPlace.on(self)"],
  "sentdefine" => ["app/models/sentdefine_place.rb", "class SentdefinePlace\n  def NAME = 1\n  def self.on(test)\n    instance_methods(false).each { |name| test.singleton_class.send(:define_method, name) { 1 } }\n  end\nend", "SentdefinePlace.on(self)"],
  "forwarded" => ["app/models/forwarded_place.rb", "class ForwardedPlace\n  def NAME = 1\nend\nclass ForwardedTo\n  def self.on(test) = test.singleton_class.delegate(*ForwardedPlace.instance_methods(false), to: :forwarded)\nend", "define_singleton_method(:forwarded) { ForwardedPlace.new }; ForwardedTo.on(self)"],
  "computedabove" => ["test/support/computedabove_place.rb", "class ComputedabovePlace < [ActionController::TestCase].first\n  tests OrdersController\n  def NAME = 1\n  def test_it = $gave = NAME\nend", ""],
  "reopened" => ["test/support/reopened_place.rb", "class PlacesTest\n  def NAME = 1\nend", ""],
  "reopenedcontroller" => ["test/support/reopenedcontroller_place.rb", "class OrdersController\n  def NAME = 1\nend", ""],
  "abovecontroller" => ["test/support/abovecontroller_place.rb", "class AbstractController::Base\n  def NAME = 1\nend", ""],
  "metal" => ["test/support/metal_place.rb", "class ActionController::Metal\n  def NAME = 1\nend", ""],
  "metalconst" => ["test/support/metalconst_place.rb", "Bottom = ActionController::Metal\nclass Bottom\n  def NAME = 1\nend", ""],
  "testconst" => ["test/support/testconst_place.rb", "class Place < ActiveSupport::TestCase\nend\nAbove = ActiveSupport::TestCase\nclass Above\n  def NAME = 1\nend", ""],
  "nestedconst" => ["test/support/nestedconst_place.rb", "module ActiveSupport\n  class TestCase\n    def NAME = 1\n  end\nend", ""],
  "minitest" => ["test/support/minitest_place.rb", "class Minitest::Test\n  def NAME = 1\nend", ""],
  "runnable" => ["test/support/runnable_place.rb", "module Minitest\n  class Runnable\n    def NAME = 1\n  end\nend", ""],
  "object" => ["test/support/object_place.rb", "class Object\n  def NAME = 1\nend", ""],
  "kernel" => ["test/support/kernel_place.rb", "module Kernel\n  def NAME = 1\nend", ""],
  "top" => ["test/support/top_place.rb", "def NAME = 1", ""],
  "initializer" => ["config/initializers/initializer_place.rb", "class ActionController::Base\n  def NAME = 1\nend", ""],
  "abstractboot" => ["config/initializers/abstractboot_place.rb", "class AbstractController::Base\n  def NAME = 1\nend", ""],
  "included" => ["app/controllers/concerns/included_place.rb", "module IncludedPlace\n  extend ActiveSupport::Concern\n  included do\n    def NAME = 1\n  end\nend", "@controller.class.include(IncludedPlace)"],
  "refined" => ["test/support/refined_place.rb", "module RefinedPlace\n  refine ActionController::TestCase do\n    def NAME = 1\n  end\nend", ""],
  "onload" => ["app/models/onload_place.rb", "class OnloadPlace\n  ActiveSupport.on_load(:action_controller_test_case) do\n    def NAME = 1\n  end\nend", "OnloadPlace"],
  "onloadtest" => ["test/support/onloadtest_place.rb", "class OnloadtestPlace\n  ActiveSupport.on_load(:active_support_test_case) do\n    def NAME = 1\n  end\nend", ""],
  "structplace" => ["app/models/structplace_place.rb", "class StructplacePlace < Struct.new(:one)\n  def NAME = 1\nend", ""],
  "ownclass" => ["app/models/ownclass_place.rb", "class OwnclassPlace\n  class << self\n    def NAME = 1\n  end\nend", ""],
  "selfeval" => ["app/models/selfeval_place.rb", "class SelfevalPlace\n  def self.on(test) = test.then { |one| def one.NAME = 1 }\nend", "SelfevalPlace.on(self)"],
  "blockinclude" => ["app/models/blockinclude_place.rb", "class BlockincludePlace\n  HELD = Module.new do\n    def NAME = 1\n  end\nend", "extend(BlockincludePlace::HELD)"],
  "eachtest" => ["app/models/eachtest_place.rb", "class EachtestPlace\n  def self.on(*all)\n    all.each do |one|\n      one.class_exec do\n        def NAME = 1\n      end\n    end\n  end\nend", "EachtestPlace.on(self.class)"],
  "viaproc" => ["app/models/viaproc_place.rb", "class ViaprocPlace\n  GIVE = proc do\n    def NAME = 1\n  end\nend", "instance_eval(&ViaprocPlace::GIVE)"],
  "viablock" => ["app/models/viablock_place.rb", "class ViablockPlace\n  def self.on(test) = test.instance_eval(&give { })\n  def self.give\n    proc do\n      def NAME = 1\n    end\n  end\nend", "ViablockPlace.on(self)"],
  "controllerconst" => ["test/support/controllerconst_place.rb", "Shown = OrdersController\nclass Shown\n  def NAME = 1\nend", ""],
  "applicationconst" => ["app/controllers/applicationconst_place.rb", "ApplicationconstPlace = OrdersController\nclass ApplicationconstPlace\n  def NAME = 1\nend", "ApplicationconstPlace"],
  "belowconst" => ["test/support/belowconst_place.rb", "Tested = ActiveSupport::TestCase\nclass Tested\n  def self.on = 1\nend\nclass Lone\n  Up = ::Tested\n  class Up\n    def NAME = 1\n  end\nend", ""],
  "constset" => ["test/support/constset_place.rb", "Object.const_set(:Raised, ActiveSupport::TestCase)\nclass Raised\n  def NAME = 1\nend", ""],
  "dslblock" => ["app/models/dslblock_place.rb", "class DslblockPlace\n  def self.shared(&block) = @shared = block\n  def self.on(test) = test.instance_eval(&@shared)\n  shared do\n    def NAME = 1\n  end\nend", "DslblockPlace.on(self)"],
  "lambda" => ["app/models/lambda_place.rb", "class LambdaPlace\n  def self.on(test) = test.singleton_class.class_eval(&lambda { |_| def NAME = 1 })\nend", "LambdaPlace.on(self)"],
  "arrow" => ["app/models/arrow_place.rb", "class ArrowPlace\n  GIVE = ->(_) { def NAME = 1 }\n  def self.on(test) = test.instance_exec(1, &GIVE)\nend", "ArrowPlace.on(self)"],
  "plainblock" => ["app/models/plainblock_place.rb", "class PlainblockPlace\n  [1].each do\n    def NAME = 1\n  end\nend", ""],
  "record" => ["app/models/record_place.rb", "class RecordPlace < ApplicationRecord\n  def NAME = 1\nend", ""]
}.freeze

folder = File.expand_path(ARGV.fetch(0))
raise "#{folder} is there" if File.exist?(folder)

tree = ENV.fetch("SIGFACTORY")
picked = PLACES.select { |name, _| ARGV[1].nil? || ARGV[1].split(",").include?(name) }
system("cp", "-a", ENV.fetch("SHOP"), folder) or raise
picked.each do |name, (path, text, _)|
  next unless path

  FileUtils.mkdir_p(File.dirname(File.join(folder, path)))
  File.write(File.join(folder, path), "#{text.gsub("NAME", "#{name}_path")}\n")
end
write = ->(path, text) { FileUtils.mkdir_p(File.dirname(File.join(folder, path))) && File.write(File.join(folder, path), text) }
write.("app/controllers/orders_controller.rb", "class OrdersController < ActionController::Base\n  def show = head(:ok)\nend\n")
write.("config/routes/places.rb", picked.keys.map { "get \"/places/#{_1}\", to: \"orders#show\", as: \"#{_1}\"\n" }.join)
routes = File.join(folder, "config/routes.rb")
File.write(routes, File.read(routes).sub(/^end\s*\z/, "  draw(:places)\nend\n"))
body = picked.map { |name, (_, _, first)| "  def test_#{name}\n    #{first.gsub("NAME", "#{name}_path")}\n    #{name}_path.nowhere\n  end\n" }.join
using = "using RefinedPlace\n" if picked.key?("refined")
write.("test/controllers/places_test.rb", "require \"test_helper\"\n#{using}class PlacesTest < ActionController::TestCase\n  tests OrdersController\n#{body}end\n")
supports = picked.values.filter_map(&:first).select { _1.start_with?("test/support") && !_1.include?("reopened_") }
helper = File.join(folder, "test/test_helper.rb")
File.write(helper, "ENV[\"RAILS_ENV\"] = \"test\"\nrequire_relative \"../config/environment\"\nrequire \"rails/test_help\"\n") unless File.exist?(helper)
File.write(helper, "#{File.read(helper)}\n#{supports.map { "require_relative \"#{_1.delete_prefix("test/").delete_suffix(".rb")}\"\n" }.join}")
File.write(File.join(folder, "test/controllers/places_test.rb"), "require_relative \"../support/reopened_place\"\n", mode: "a") if picked.key?("reopened")
out, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "test", "test/controllers/places_test.rb", chdir: folder)
errors = out.scan(/^PlacesTest#test_(\w+).*:\n(.*)$/).to_h
abort out.lines.last(12).join if errors.empty?
gave = picked.keys.to_h { |name| [name, errors.fetch(name, "no error")[/method 'nowhere' for (.*)/, 1] || errors.fetch(name, "no error")[0, 90]] }
File.write(File.join(folder, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
said = %w[rbs check].map { |command| Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil }, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", command, *(["--no-baseline"] if command == "check"), chdir: folder).first }
abort said.first.lines.last(5).join unless said.first.match?(/^wrote /)
file = Dir[File.join(folder, "sig/sigfactory/**/*.rbs")].map { File.read(_1) }.join
declared = file[/^module ::Sigfactory::RouteTestedHelpers\n.*?^end/m].to_s.scan(/def (\w+)_path:/).flatten
puts said.last.lines.last(3) if declared.empty?
counts = Hash.new(0)
picked.each_key do |name|
  text = gave[name].include?("String")
  verdict = declared.include?(name) ? (text ? "right" : "WRONG") : (text ? "missed" : "fine")
  counts[verdict] += 1
  puts format("%-7s %-20s Rails: %s", verdict, name, gave[name])
end
p counts
