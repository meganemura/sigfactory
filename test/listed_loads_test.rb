# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/listed_loads"

# Which loads run the files of a list that the text gives: the shop runs the
# same line in LiteralConstantsShopTest.
class ListedLoadsTest < Minitest::Test
  PATH = "lib/tally/engine.rb"

  def of(line, more = {}) = Sigfactory::ListedLoads.of({ PATH => "module Tally\n  #{line}\nend\n", **more }).fetch(PATH, {}).values

  def test_a_list_of_files_and_a_block_that_only_loads
    { 'Dir[File.join(__dir__, "tasks/", "**/*.rake")].each { |file| load file }' => "lib/tally/tasks/**/*.rake",
      'Dir["#{__dir__}/tasks/*.rake"].sort.each { load it }' => "lib/tally/tasks/*.rake",
      '::Dir.glob(Rails.root.join("lib/tasks/*.rake")).to_a.each { Kernel.load(_1) }' => "lib/tasks/*.rake" }.each do |line, pattern|
      assert_equal [pattern], of(line), line
    end
  end

  def test_what_the_text_does_not_settle
    ['Dir["lib/tasks/*.rake"].each { |file| load file }', 'Dir["#{ENV["HOME"]}/*.rake"].each { |file| load file }', 'Dir[Rails.root.join("**/*.rake")].each { |file| load file }',
     'Dir[Rails.root.join("lib/../../*.rake")].each { |file| load file }', 'Dir[Rails.root.join("lib/*.rake"), given].each { |file| load file }', 'Dir[Rails.root.join("lib/*.rake")].map { given }.each { |file| load file }',
     'Dir[Rails.root.join("lib/*.rake")].each { |file| load file, true }', 'Dir[Rails.root.join("lib/*.rake")].each { |file| load given }', 'Dir[Rails.root.join("lib/*.rake")].each { |file| file << "x"; load file }',
     'Dir[Rails.root.join("lib/*.rake")].each { |file, more = given| load more }', 'Dir[Rails.root.join("lib/*.rake")].each { |file| given.load file }', 'Dir.glob("*.rake", base: given).each { |file| load file }',
     'Dir[Rails.root.join("lib/*.rake")].each(given) { |file| load file }', 'Shelf::Dir[Rails.root.join("lib/*.rake")].each { |file| load file }'].each { |line| assert_empty of(line), line }
  end

  def test_a_class_beside_the_one_of_the_load
    related = ->(text) { Sigfactory::ListedLoads.related?(Sigfactory::Trees.of(text).value, Set["Engine"]) }
    ["class Low < Engine\nend\n", "class Low < Tally::Engine\nend\n", "class Engine < Base\nend\n", "class Low < build(1)\nend\n", "class Low < Base[1]\nend\n", "Low = Class.new(Tally::Engine)\n", "Low = Class.new(base)\n"].each { assert related.(_1), _1 }
    ["class Engine < ::Rails::Engine\nend\n", "class Engine < Rails::Engine\nend\n", "class Engine\nend\n", "class Low < Base\nend\n", "Low = Class.new(Base) { 1 }\n", "Low = Class.new\n",
     "class Low < ActiveRecord::Migration[6.1]\n  def up = say(\"Engine\")\nend\n"].each { refute related.(_1), _1 }
  end

  def test_what_a_text_may_change
    line = 'Dir[Rails.root.join("lib/tasks/*.rake")].each { |file| load file }'
    ["def Dir.[](*) = given\n", "Shelf = Dir\n", "allow(Dir).to receive(:[])\n", "Object.const_get(\"Dir\")\n", "class Array\n  def each = yield(given)\nend\n", "Array.prepend(Late)\n", "Array.class_eval { def each = yield(given) }\n",
     "module Tally\n  class Dir\n  end\nend\n", "module Late\n  refine(Array) { def each = yield(given) }\nend\n",
     "class Object::Dir\n  def self.[](*) = given\nend\n", "class ::Object::Array\n  def each = yield(given)\nend\n", "Top = Object\nclass Top::Dir\n  def self.[](*) = given\nend\n"].each { |text| assert_empty of(line, "lib/late.rb" => text), text }
    ["Dir.mkdir(\"x\") unless Dir.exist?(\"x\")\n", "list.is_a?(Array) && Array.new(2)\n", "Array.include(Late)\n"].each { |text| assert_equal ["lib/tasks/*.rake"], of(line, "lib/late.rb" => text), text }
  end

  # A stub answers for its own method alone, and one that calls the original
  # changes nothing.
  def test_a_stub_in_a_test
    line = 'Dir[File.join(__dir__, "tasks/*.rake")].each { |file| load file }'
    ["allow(Dir).to receive(:exist?).with(path).and_return(false)\n", "expect(::Dir).not_to receive(:mkdir)\n", "allow(Dir).to receive(:glob).with(File.join(path, \"*\")).and_return([])\n", "allow(File).to receive(:join).and_call_original\n",
     "allow(File).to receive(:directory?)\n"].each { |text| assert_equal ["lib/tally/tasks/*.rake"], of(line, "spec/a_spec.rb" => text), text }
    ["allow(Dir).to receive(:[]).with(path).and_return([])\n", "allow(Dir).to receive(name)\n", "allow(Dir).to receive(:exist?) { Dir.extend(Late) }\n", "allow(Dir).to receive(:exist?).and_wrap_original { |exist| exist.receiver.extend(Late) }\n", "allow(Dir).to receive(:send)\n",
     "allow(Dir).to receive(:mkdir).and_return(Dir)\n", "allow(Dir).to receive_messages(mkdir: 1, \"[]\": [])\n", "allow(Dir, Late).to receive(:mkdir)\n", "allow(File).to receive(:join).and_return(path)\n", "allow(File).to receive(:join).with(1).and_call_original.and_return(path)\n",
     "allow(File).to receive(:join) { path }.and_call_original\n"].each { |text| assert_empty of(line, "spec/a_spec.rb" => text), text }
    assert_empty of(line.sub("Dir[", "Dir.glob(").sub("]", ")"), "spec/a_spec.rb" => "allow(Dir).to receive(:glob).and_return([])\n")
  end

  # `class Shelf::File` gives another class to code in Shelf alone.
  def test_a_class_of_the_same_name_in_another
    line = 'Dir[File.join(__dir__, "tasks/*.rake")].each { |file| load file }'
    file = "class Shelf::File\n  def flock(_mode) = 42\nend\n"
    ["", "Shelf.open\n", "include Shelf::Helpers\n"].each { |more| assert_equal ["lib/tally/tasks/*.rake"], of(line, "spec/file.rb" => file, "spec/a_spec.rb" => more), more }
    ["module Shelf\nend\n", "module Tally\n  include Shelf\nend\n", "class Tray < Shelf\nend\n", "extend Object.const_get(\"Shelf\")\n", "Shelf.instance_eval { hand(self) }\n", "Other = Late::Shelf\n"].each { |more| assert_empty of(line, "spec/file.rb" => file, "spec/a_spec.rb" => more), more }
    assert_empty of(line, "spec/file.rb" => "class Tally::File\nend\n")
    assert_empty of(line, "spec/file.rb" => "class Tally::Dir\nend\n")
  end
end
