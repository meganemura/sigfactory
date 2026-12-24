# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/loaded_blocks"

class LoadedBlocksTest < Minitest::Test
  def named(text) = Sigfactory::LoadedBlocks.named({ "a.rb" => text }).fetch("a.rb")

  def test_the_parameter_of_a_block_that_a_loader_runs_is_the_class_it_names
    { "Rails.autoloaders.main.on_load(\"Shop::Shelf\") do |shelf|\n  shelf.include Loud\n  shelf.before_action :go\nend\n" =>
        "Rails.autoloaders.main.on_load(\"Shop::Shelf\") do |shelf|\n  ::Shop::Shelf.include Loud\n  ::Shop::Shelf.before_action :go\nend\n",
      "::Rails.autoloaders.once.on_load(\"Shelf\") { it.prepend Loud }" => "::Rails.autoloaders.once.on_load(\"Shelf\") { ::Shelf.prepend Loud }",
      "Rails.autoloaders.once.on_load(\"Shelf\") { _1.prepend Loud }" => "Rails.autoloaders.once.on_load(\"Shelf\") { ::Shelf.prepend Loud }",
      "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf, _path| put(\"é\", shelf) }" => "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf, _path| put(\"é\", ::Shelf) }" }.each do |text, out|
      assert_equal out, named(text)
    end
  end

  def test_a_block_whose_parameter_the_text_does_not_settle_stays
    ["Rails.autoloaders.main.on_load { |path, shelf| shelf.include Loud }", "Rails.autoloaders.main.on_load(name) { |shelf| shelf.include Loud }",
     "loader.on_load(\"Shelf\") { |shelf| shelf.include Loud }", "Rails.autoloaders.main.on_load(\"Shelf\", 1) { |shelf| shelf.include Loud }",
     "Rails.autoloaders.main.on_load(\"\#{kind}\") { |shelf| shelf.include Loud }", "Rails.autoloaders.main.on_load(\"shelf\") { |shelf| shelf.include Loud }",
     "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| shelf = Array; shelf.include Loud }", "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| shelf ||= Array; shelf.include Loud }",
     "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| shelf, b = Array, 1; shelf.include Loud }", "Rails.autoloaders.main.on_load(\"Shelf\") { |(shelf)| shelf.include Loud }",
     "Rails.autoloaders.main.on_load(\"Shelf\") { |*shelf| shelf.include Loud }", "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| [Array].each { |shelf| shelf.include Loud } }",
     "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| put { 1 }; shelf.include Loud }", "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| binding.local_variable_set(:shelf, Array); shelf.include Loud }",
     "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| eval(\"shelf = Array\"); shelf.include Loud }", "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| put(shelf:) }",
     "Rails.autoloaders.main.on_load(\"Shelf\", &put)", "Rails.autoloaders.main.on_load(\"Shelf\") { }", "Rails.autoloaders.main.on_load(\"Shelf\")"].each do |text|
      assert_equal text, named(text)
    end
  end

  def test_the_paths_are_those_that_a_loader_waits_for
    text = "Rails.autoloaders.once.on_load(\"Shop::Shelf\") { it.prepend Loud }\nRails.autoloaders.main.on_load(name) { }\nloader.on_load(\"Box\") { }\nActiveSupport.on_load(:active_record) { }\n"
    assert_equal ["Shop::Shelf"], Sigfactory::LoadedBlocks.paths(text)
    assert_empty Sigfactory::LoadedBlocks.paths("on_load(")
  end

  def test_an_app_that_may_have_another_on_load_is_not_plain
    ["class Zeitwerk::Loader\n  def on_load(path) = yield(Array)\nend", "module Rails\n  def self.autoloaders = LOADERS\nend", "Rails.define_singleton_method(:autoloaders) { LOADERS }",
     "class << Rails.autoloaders\n  def main = LOADER\nend", "Zeitwerk::Loader.alias_method(\"on_load\", :other)"].each do |text|
      refute Sigfactory::LoadedBlocks.plain?({ "a.rb" => text }), text
    end
    assert Sigfactory::LoadedBlocks.plain?({ "a.rb" => "Rails.autoloaders.main.on_load(\"Shelf\") { |shelf| shelf.include Loud }\nlayout \"main\"\nActiveSupport.on_load(:active_record) { include Loud }\n" })
  end

  def test_texts_with_no_such_block_are_given_back
    texts = { "a.rb" => "Rails.autoloaders.main.ignore(\"lib\")\n", "b.rb" => "\xff autoloaders" }

    assert_same texts, Sigfactory::LoadedBlocks.named(texts)
  end
end
