# frozen_string_literal: true

require "test_helper"
require "sigfactory/library_cache"
require "sigfactory/every_answer"
require "sigfactory/name_definers"

# What a boot keeps of the libraries' texts for the next one, and what makes
# it read them again.
class LibraryCacheTest < Minitest::Test
  MACRO = "module Lib\n  def field(name) = define_method(name) { 1 }\nend\n"

  def test_a_value_is_read_back_under_its_key_alone
    in_dir do |dir|
      path = File.join(dir, "cache/libraries.json")
      Sigfactory::LibraryCache.new(path).write("a", "1", ["x"])

      assert_equal ["x"], Sigfactory::LibraryCache.new(path).read("a", "1")
      assert_nil Sigfactory::LibraryCache.new(path).read("a", "2")
      assert_nil Sigfactory::LibraryCache.new(path).read("b", "1")
    end
  end

  def test_a_file_that_holds_something_else_is_no_cache
    in_dir do |dir|
      path = File.join(dir, "libraries.json")
      ["{", "[1]", "{\"a\": 1}"].each do |text|
        File.write(path, text)

        assert_nil Sigfactory::LibraryCache.new(path).read("a", "1"), text
      end
    end
  end

  def test_two_lists_of_texts_give_two_keys
    keys = [%w[ab c], %w[a bc], %w[abc], ["ab", "", "c"]].map do |texts|
      key = Sigfactory::LibraryCache.key(__FILE__)
      texts.each { Sigfactory::LibraryCache.add(key, _1) }
      key.hexdigest
    end

    assert_equal keys.uniq, keys
  end

  def test_a_definer_is_read_again_where_a_text_a_library_or_an_asked_name_changed
    in_dir do |dir|
      cache = Sigfactory::LibraryCache.new
      file = File.join(dir, "lib.rb")
      File.write(file, MACRO)
      names = lambda do |library: "lib", asked: ["nil?"]|
        Sigfactory::NameDefiners.new([file], asked, cache: cache) { library }.definers(Set[], Set[]).map(&:name) - %w[define new]
      end

      assert_equal %w[field], names.call
      read = cache.read("name_definers", kept(cache))

      assert_equal %w[field], names.call
      assert_same read, cache.read("name_definers", kept(cache)), "nothing changed"
      [{ library: "other" }, { asked: ["present?"] }].each do |change|
        before = kept(cache)
        names.call(**change)

        refute_equal before, kept(cache), change.to_s
      end
      File.write(file, MACRO.sub("field", "column"))

      assert_equal %w[column], names.call
    end
  end

  # The process says which modules it mixes in, so that is asked each time.
  def test_what_the_process_says_is_not_kept
    in_dir do |dir|
      cache = Sigfactory::LibraryCache.new
      file = File.join(dir, "lib.rb")
      File.write(file, MACRO)
      found = ->(within, extended) { Sigfactory::NameDefiners.new([file], ["nil?"], cache: cache) { "lib" }.definers(within, extended).find { _1.name == "field" } }

      assert_equal [false, false], found.call(Set[], Set[]).then { [_1.within, _1.extended] }
      assert_equal [true, false], found.call(Set["Lib"], Set[]).then { [_1.within, _1.extended] }
      assert_equal [false, true], found.call(Set[], Set["Lib"]).then { [_1.within, _1.extended] }
    end
  end

  def test_a_file_that_gave_no_body_is_read_again_once_it_changes
    in_dir do |dir|
      cache = Sigfactory::LibraryCache.new
      file = File.join(dir, "lib.rb")
      gives = -> { Sigfactory::EveryAnswer.new([BasicObject, Kernel, NilClass], files: [file], cache: cache) { File.basename(_1) }.answers.fetch("nil?").gives }
      File.write(file, "class Odd\n  def size = nil?\nend\n")

      assert_equal %w[bool bool], [gives.call, gives.call]
      File.write(file, "class Odd\n  def nil? = 1\nend\n")

      assert_nil gives.call
    end
  end

  private

  def kept(cache) = cache.instance_variable_get(:@held).fetch("name_definers").fetch("key")

  def in_dir(&) = Dir.mktmpdir(&)
end
