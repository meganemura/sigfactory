# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/name_definers"

# Which methods of a library define a method by a name they are handed, and
# where in a call it stands.
class NameDefinersTest < Minitest::Test
  # A text of a library with the places of the methods it has.
  TEXTS = {
    "module Kit\n  def make(name) = define_method(name) { 1 }\nend\n" => { "make" => %w[0] },
    "module Kit\n  def make(*names) = names.each { |name| define_method(name) { 1 } }\nend\n" => { "make" => %w[0+] },
    "module Kit\n  def make(names) = names.each { define_method(_1) { 1 } }\nend\n" => { "make" => %w[0] },
    "module Kit\n  def make(owner, name) = owner.define_singleton_method(\"\#{name}?\") { 1 }\nend\n" => { "make" => %w[1] },
    "module Kit\n  def make(name) = define_method(\"\#{name}!\") { 1 }\nend\n" => {},
    "module Kit\n  def make(name) = class_eval(\"def \#{name}; 1; end\")\nend\n" => { "make" => %w[0] },
    "module Kit\n  def make(name)\n    code = <<~RUBY\n      def \#{name}?\n        1\n      end\n    RUBY\n    module_eval(code)\n  end\nend\n" => { "make" => %w[0] },
    "module Kit\n  def make(name, value) = class_eval(\"def a; \#{value}; end\")\nend\n" => {},
    "module Kit\n  def make(name) = part(1, name)\n  def part(size, name) = attr_reader(name)\nend\n" => { "make" => %w[0], "part" => %w[1] },
    "module Kit\n  def make(name, as: name) = attr_reader(as)\nend\n" => { "make" => %w[as:] },
    "module Kit\n  def make(name, **options) = attr_reader(options[:as])\nend\n" => { "make" => %w[as:] },
    "module Kit\n  def make(name, **options) = part(name, **options)\n  def part(name, as: nil, to: nil) = attr_reader(as)\nend\n" => { "make" => %w[as:], "part" => %w[as:] },
    "module Kit\n  def make(name, default: nil) = part(name, default: default)\n  def part(*names, default: nil) = attr_reader(*names)\nend\n" => { "make" => %w[0], "part" => %w[0+] },
    "class Kit\n  def initialize(name) = @name = name\n  def build = Object.define_method(@name) { 1 }\nend\n" => { "new" => %w[0] },
    "module Kit\n  def make(name) = attr_reader(name)\n  alias made make\nend\n" => { "make" => %w[0], "made" => %w[0] },
    "module Kit\n  def make(name) = send(:define_method, name) { 1 }\nend\n" => { "make" => %w[0] },
    "module Kit\n  def make(names) = Struct.new(*names)\nend\n" => { "make" => %w[0] },
    "module Kit\n  def make(name) = [name, name.size]\nend\n" => {},
    "module Kit\n  def make(name) = keep(name)\nend\n" => {}
  }.freeze

  def test_each_method_that_defines_one_by_a_name_it_is_handed
    TEXTS.each do |text, places|
      assert_equal places, found({ "a.rb" => text }).to_h { [_1.name, _1.places] }, text
    end
  end

  def test_what_says_which_calls_may_reach_a_method
    text = <<~RUBY
      module Kit
        module ClassMethods
          def shared(name) = attr_reader(name)
        end

        class Row
          def self.own(name) = attr_reader(name)

          def each(name, **options) = attr_reader(name)

          private

          def inner(name) = attr_reader(name)
        end

        module Tools
          module_function

          def tool(name) = attr_reader(name)
        end

        module Part
          def part(name) = attr_reader(name)
        end
      end

      class Module
        def core(name) = attr_reader(name)
      end
    RUBY
    rows = found({ "a.rb" => text }, within: Set["Kit::Part"]).to_h { [_1.name, _1] }

    assert_equal({ "shared" => "module", "own" => "singleton", "each" => "class", "inner" => "class", "tool" => "singleton", "part" => "module", "core" => "core" }, rows.transform_values(&:kind).sort_by { |name, _| %w[shared own each inner tool part core].index(name) }.to_h)
    assert_equal ["inner"], rows.values.select(&:hidden).map(&:name)
    assert_equal ["each"], rows.values.select(&:keywords).map(&:name)
    assert_equal ["part"], rows.values.select(&:within).map(&:name)
    assert_equal ["shared"], rows.values.select(&:extended).map(&:name)
  end

  # A module that its library, and no other, extends by its bare name.
  def test_a_module_that_a_library_mixes_into_a_class_answers_on_one
    text = "module Kit\n  module Tools\n    def make(name) = attr_reader(name)\n  end\nend\n"

    assert_equal [true], found({ "kit/a.rb" => text, "kit/b.rb" => "Order.extend(Tools)\n" }).map(&:extended)
    assert_equal [false], found({ "kit/a.rb" => text, "other/b.rb" => "Order.extend(Tools)\n" }).map(&:extended)
    assert_equal [true], found({ "kit/a.rb" => text, "other/b.rb" => "Order.extend Kit::Tools\n" }).map(&:extended)
  end

  # Another library's method of a name is not the one that is called.
  def test_a_call_goes_on_in_its_own_library_and_in_ruby_s_classes
    first = "module Kit\n  def make(name) = part(name)\nend\n"
    made = ->(owner, folder) { found({ "kit/a.rb" => first, "#{folder}/b.rb" => "module #{owner}\n  def part(name) = attr_reader(name)\nend\n" }).map(&:name) }

    assert_equal %w[make part], made.call("Kit", "kit")
    assert_equal %w[part], made.call("Other", "other")
    assert_equal %w[make part], made.call("Kernel", "other")
  end

  def test_the_places_that_meet
    meets = ->(taken, given) { Sigfactory::NameDefiners.meets?(taken, given) }

    assert meets.call("0", "0") && meets.call("1+", "3") && meets.call("2", "0+") && meets.call("**", "as:") && meets.call("as:", "**")
    refute meets.call("0", "1") || meets.call("1+", "0") || meets.call("0", "as:") || meets.call("as:", "to:")
  end

  private

  def found(texts, within: Set[], extended: Set[])
    Dir.mktmpdir do |dir|
      texts.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      path = File.join(dir, "kept/libraries.json")
      cold, warm = Array.new(2) do
        definers = Sigfactory::NameDefiners.new(texts.keys.map { File.join(dir, _1) }, ["nil?"], cache: Sigfactory::LibraryCache.new(path)) { |file| file.delete_prefix("#{dir}/").split("/").first.to_s }
        definers.definers(within, extended).reject { %w[Data Struct].include?(_1.owner) }
      end
      assert_equal cold, warm, "what the last boot kept"
      cold
    end
  end
end
