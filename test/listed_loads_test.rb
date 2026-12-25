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

  def test_what_a_text_may_change
    line = 'Dir[Rails.root.join("lib/tasks/*.rake")].each { |file| load file }'
    ["def Dir.[](*) = given\n", "Shelf = Dir\n", "allow(Dir).to receive(:[])\n", "Object.const_get(\"Dir\")\n", "class Array\n  def each = yield(given)\nend\n", "Array.prepend(Late)\n", "Array.class_eval { def each = yield(given) }\n",
     "module Tally\n  class Dir\n  end\nend\n", "module Late\n  refine(Array) { def each = yield(given) }\nend\n"].each { |text| assert_empty of(line, "lib/late.rb" => text), text }
    ["Dir.mkdir(\"x\") unless Dir.exist?(\"x\")\n", "list.is_a?(Array) && Array.new(2)\n", "Array.include(Late)\n"].each { |text| assert_equal ["lib/tasks/*.rake"], of(line, "lib/late.rb" => text), text }
  end
end
