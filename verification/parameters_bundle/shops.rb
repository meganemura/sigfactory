# frozen_string_literal: true

# Writes one booted shop a form into s/: the parameters of a test class, and
# a name that a text gives the app's class by a way the pattern does not see.
BOX = "class Box\n  def initialize(size) = @size = size\n  def size = @size\nend\n"
MAKE = "class Make\n  def one = Box.new(\"a\")\nend\n"
TEST = lambda do |rest, body = "packed(\"a\")"|
  { "test/parcel_test.rb" => "require_relative \"test_helper\"\n\nclass ParcelTest < ActiveSupport::TestCase\n  test \"one\" do\n    #{body}\n    assert size\n  end\n\n  #{rest}\n\n  def size = @size\nend\n" }
end
FORMS = {
  "test_control" => [TEST.("def packed(size = 1) = @size = size"), "ParcelTest#size"],
  "test_setup" => [TEST.("def setup(size = 1) = @size = size", "setup(\"a\")"), "ParcelTest#size"],
  "test_before_setup" => [TEST.("def before_setup(size = 1)\n    @size = size\n    super()\n  end", "before_setup(\"a\")"), "ParcelTest#size"],
  "test_hook" => [TEST.("def after_all(size = 1) = @size = size\n  setup :after_all", "after_all(\"a\")"), "ParcelTest#size"],
  "test_name" => [TEST.("def test_it(size = 1) = @size = size", "test_it(\"a\")"), "ParcelTest#size"],
  "test_name_of_a_module" => [{ **TEST.("include Packing", "packed(\"a\")"), "test/packing.rb" => "module Packing\n  def packed(size = 1) = @size = size\nend\n" }, "ParcelTest#size"],
  "test_module_elsewhere" => [{ **TEST.("include Packing", "packed(\"a\")"), "test/packing.rb" => "module Packing\n  def packed(size = 1) = @size = size\nend\n", "app/controllers/packs_controller.rb" => "class PacksController < ActionController::Base\n  include Packing if defined?(Packing)\nend\n" }, "ParcelTest#size"],
  "new_control" => [{ "app/models/box.rb" => BOX, "app/models/make.rb" => MAKE }, "Box#size"],
  "new_library" => [{ "app/models/box.rb" => BOX, "app/models/make.rb" => MAKE, "lib/tasks/pack.rake" => "Packer::RakeTask.new(5)\n" }, "Box#size"],
  "new_loop" => [{ "app/models/box.rb" => BOX, "app/models/make.rb" => MAKE + "module Shelf\n  for Pack in [Box] do end\n  def self.one = Pack.new(5)\nend\n" }, "Box#size"],
  "new_nested" => [{ "app/models/box.rb" => BOX, "app/models/make.rb" => MAKE + "module Shelf\n  FIRST, (OTHER, Pack) = 1, [1, Box]\n  def self.one = Pack.new(5)\nend\n" }, "Box#size"],
  "new_next_line" => [{ "app/models/box.rb" => BOX, "app/models/make.rb" => MAKE + "module Shelf\n  Pack \\\n    = Box\n  def self.one = Pack.new(5)\nend\n" }, "Box#size"]
}.freeze
Dir.mkdir("s") unless Dir.exist?("s")
FORMS.each do |name, (files, target)|
  write = { "config/sigfactory.rb" => "Sigfactory.infer_types = true\nSigfactory.check_tests = true\n", **files }
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{{ "write" => write }.inspect}.freeze\nCASES = [[#{name.inspect}, nil, \":odd\", #{target.inspect}]].freeze\n")
end
