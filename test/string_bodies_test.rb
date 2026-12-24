# frozen_string_literal: true

require "test_helper"

class StringBodiesTest < Minitest::Test
  FORM = <<~'RUBY'
    class PlainForm < Form
      %i[text email].each do |field|
        class_eval <<~CODE, __FILE__, __LINE__ + 1
          def #{field}_field(name, options = {})
            super(name, plain(options))
          end
        CODE
      end

      def plain(options) = options
    end
  RUBY

  def plain(text, made = { "a.rb:3" => ["PlainForm"] })
    out = Sigfactory::StringBodies.new(made).plain({ "a.rb" => text }).fetch("a.rb")
    assert_equal text.lines.size, out.lines.size
    assert_predicate Prism.parse(out), :success?
    out
  end

  def test_a_string_that_a_class_ran_reads_as_its_block
    assert_equal <<~'RUBY', plain(FORM)
      class PlainForm < Form
        %i[text email].each do |field|
          class_eval {
            define_method("#{field}_field") do |name, options = {}|
              super(name, plain(options))
            end
      }
        end

        def plain(options) = options
      end
    RUBY
  end

  def test_the_app_says_where_the_methods_are
    [{}, { "a.rb:3" => [] }, { "a.rb:3" => ["Order"] }, { "a.rb:3" => %w[Order PlainForm] }, { "a.rb:4" => ["PlainForm"] }].each do |made|
      assert_equal FORM, plain(FORM, made), made
    end
  end

  # The checker reads no string, so the calls in one count as in a file that
  # the check leaves out.
  def test_the_code_of_the_strings_stands_alone
    apart = Sigfactory::StringBodies.new({ "a.rb:3" => ["PlainForm"] })
    assert_equal({ "the string in a.rb" => <<~'RUBY' }, apart.apart({ "a.rb" => FORM, "b.rb" => FORM }))


      PlainForm.class_eval {
            define_method("#{field}_field") do |name, options = {}|
              super(name, plain(options))
            end
      }
    RUBY
    assert_empty Sigfactory::StringBodies.new({}).apart({ "a.rb" => FORM })
    assert_empty Sigfactory::StringBodies.new({ "a.rb:3" => ["Order"] }).apart({ "a.rb" => FORM })
  end

  # Each code of the string, with what it is in the block.
  SLOTS = {
    "def self.\#{field} = 1" => nil,
    "def self.\#{field}\n1\nend" => "define_singleton_method(\"\#{field}\") do\n1\nend",
    "def \#{field}=(value)\n@\#{field} = value\nend" => "define_method(\"\#{field}=\") do |value|\ninstance_variable_set(\"@\#{field}\", value)\nend",
    "def \#{field}?\n!@\#{field}.nil?\nend" => "define_method(\"\#{field}?\") do\n!instance_variable_get(\"@\#{field}\").nil?\nend",
    "def \#{field}\n@\#{field} ||= order.\#{field}\nend" => "define_method(\"\#{field}\") do\n(instance_variable_get(\"@\#{field}\") || instance_variable_set(\"@\#{field}\", order.send(\"\#{field}\")))\nend",
    "def \#{field}\nread_\#{field}(1, 2)\nend" => "define_method(\"\#{field}\") do\nsend(\"read_\#{field}\", 1, 2)\nend",
    "private def \#{field}(a)\na\nend" => "private (define_method(\"\#{field}\") do |a|\na\nend)",
    "private :\#{field}" => "private :\"\#{field}\"",
    # A value on its own may be any code.
    "def \#{field}\n\#{field}\nend" => nil,
    "\#{field}" => nil,
    "class \#{field}\nend" => nil,
    "def total\n\#{field}.first\nend" => nil,
    "Order.\#{field} = 1" => nil,
    # What a block cannot do, or does another way.
    "def \#{field}\nyield\nend" => nil,
    "def \#{field}(...)\nread(...)\nend" => nil,
    "def \#{field}(a)\nsuper\nend" => nil,
    "def \#{field}(a = 1 | 2)\na\nend" => nil,
    "def \#{field}(field)\n:\#{field}\nend" => nil,
    "def \#{field}\nfield\nend" => nil,
    "def \#{field}\n\"\\n\"\nend" => nil,
    "class ::Order\ndef \#{field}\n1\nend\nend" => nil
  }.freeze

  def test_a_value_reads_as_the_name_it_stands_in
    SLOTS.each do |code, block|
      text = "class Box\n  NAMES.each do |field|\n    class_eval <<~CODE\n#{code}\n    CODE\n  end\nend\n"
      wanted = block ? text.sub("class_eval <<~CODE", "class_eval {").sub(code) { block }.sub(/^    CODE\n/, "}\n") : text
      assert_equal wanted, plain(text, { "a.rb:3" => ["Box", "Box."] }), code
    end
  end

  # A string that runs again after the boot, or on another object, stays.
  def test_only_code_that_runs_as_the_class_is_read_counts
    [
      "class Box\n  def self.add(field)\n    class_eval <<~CODE\n      def \#{field}\n        1\n      end\n    CODE\n  end\nend\n",
      "class Box\n  ADD = lambda do |field|\n    class_eval <<~CODE\n      def \#{field}\n        1\n      end\n    CODE\n  end\nend\n",
      "class Box\n  included do |field|\n    class_eval <<~CODE\n      def \#{field}\n        1\n      end\n    CODE\n  end\nend\n",
      "class Box\n  NAMES.each do |field|\n    Lid.class_eval <<~CODE\n      def \#{field}\n        1\n      end\n    CODE\n  end\nend\n",
      "class Box\n  NAMES.each do |field|\n    class_eval(<<~CODE, file)\n      def \#{field}\n        1\n      end\n    CODE\n  end\nend\n"
    ].each { |text| assert_equal text, plain(text, { "a.rb:3" => ["Box"] }), text }
  end

  # The block may define any name of its own class, and none of another one.
  def test_the_readers_ask_the_block
    order = "class Order\n  def total = 5\nend\n"
    form = FORM.sub("  def plain", "  def note_field = 5\n\n  def plain")
    places = ->(made) { files = { "order.rb" => order, "a.rb" => form }; Sigfactory::Redefined.places(Sigfactory::Renamed.new(files, made).plain(files)).keys }
    assert_includes places.({}), ["order.rb", 2]
    seen = places.({ "a.rb:3" => ["PlainForm"] })
    refute_includes seen, ["order.rb", 2]
    assert_includes seen, ["a.rb", 10]
  end
end
