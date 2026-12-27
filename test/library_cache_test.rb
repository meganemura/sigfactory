# frozen_string_literal: true

require "test_helper"
require "sigfactory/library_cache"
require "sigfactory/reflect"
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

  # A class of a file in another encoding may have such a name.
  def test_a_value_with_no_json_is_not_kept
    in_dir do |dir|
      path = File.join(dir, "libraries.json")
      Sigfactory::LibraryCache.new(path).write("a", "1", ["\xA4\xA2"])

      assert_nil Sigfactory::LibraryCache.new(path).read("a", "1")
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

  def test_a_name_literal_keeps_the_refusal_but_explains_the_match
    in_dir do |dir|
      cache = Sigfactory::LibraryCache.new
      file = File.join(dir, "catalog.rb")
      methods = %w[total subtotal].product([[%w[req x], %w[req y]]])
      literal = "name literal at a library catalog.rb:1"
      call = "a library catalog.rb:1"
      {
        'WORDS = Set.new ["total", "width"]' => literal,
        'WORDS = [:total]' => literal,
        'WORDS = %w[total width]' => literal,
        'WORDS = %i[total width]' => literal,
        'x.total(1, 2)' => call,
        'x.send(:total, 1, 2)' => call,
        'x.public_send("total", 1, 2)' => call,
        'x.total(1)' => nil,
        'x.respond_to?(:total)' => nil,
        'x.total(1, 2); names = [:total]' => call
      }.each do |text, expected|
        File.write(file, text)
        2.times do
          actual = Sigfactory::Reflect.library_runs(methods, [file], cache).to_h { [_1[:name], _1[:place]] }
          assert_equal({ "total" => expected, "subtotal" => nil }, actual, text)
        end
      end
    end
  end

  def test_a_place_that_runs_a_method_is_read_for_the_methods_that_are_new
    in_dir do |dir|
      cache = Sigfactory::LibraryCache.new
      files = %w[one.rb two.rb].map { File.join(dir, _1) }
      File.write(files[0], "x.size\n")
      File.write(files[1], "\nx.fetch!(1)\ny.store!(2)\n")
      one = ["fetch!", [%w[req key]]]
      two = ["store!", [%w[req key]]]
      none = ["drop!", [%w[req key]]]
      places = ->(*methods) { Sigfactory::Reflect.library_runs(methods, files, cache).to_h { [_1[:name], _1[:place]&.delete_prefix("a library ")&.then { |at| at[/\S+\z/] }] } }

      assert_equal({ "drop!" => nil, "fetch!" => "two.rb:2" }, places.call(one, none))
      kept = cache.read("library_runs", key_of(cache))

      assert_equal({ "fetch!" => "two.rb:2" }, places.call(one))
      assert_same kept, cache.read("library_runs", key_of(cache)), "no method is new"
      assert_equal({ "fetch!" => "two.rb:2", "store!" => "two.rb:3" }, places.call(one, two))
      File.write(files[0], "x.fetch!(1)\n")

      assert_equal({ "fetch!" => "one.rb:1", "store!" => "two.rb:3" }, places.call(one, two))
    end
  end

  private

  def key_of(cache) = cache.instance_variable_get(:@held).fetch("library_runs").fetch("key")

  def kept(cache) = cache.instance_variable_get(:@held).fetch("name_definers").fetch("key")

  def in_dir(&) = Dir.mktmpdir(&)
end
