# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/unsaid_writes"

class UnsaidWritesTest < Minitest::Test
  TEXT = <<~'RUBY'
    class Shelf
      @all = 1
      def fill
        @a = 1
        case 1
        in Integer then @b = 1
        end
        [1].each { @c = 1 }
        @d, (@e, *@f) = 1, [2]
      end
      def self.make = @g = 1
      class Row
        def set = @h ||= 1
      end
    end
    class Shop::Till
      def set = @i += 1
    end
  RUBY

  def assignment(line, name) = Sigfactory::Results::Assignment.new(path: "a.rb", line: line, owner: "::Shelf", name: name, type: "::Integer", within: "fill", singleton: false)

  def test_lists_each_write_with_the_class_whose_object_it_is_on
    assert_equal [[2, "@all", nil], [4, "@a", "::Shelf"], [6, "@b", "::Shelf"], [8, "@c", nil], [9, "@d", "::Shelf"], [9, "@e", "::Shelf"], [9, "@f", "::Shelf"],
                  [11, "@g", nil], [13, "@h", "::Shelf::Row"], [17, "@i", nil]], Sigfactory::UnsaidWrites.in_text(TEXT).sort
  end

  def test_names_only_the_writes_that_have_no_row
    writes = Sigfactory::UnsaidWrites.new({ "a.rb" => TEXT })
    said = [[2, "@all"], [4, "@a"], [9, "@d"], [9, "@e"], [9, "@f"], [11, "@g"], [17, "@i"]].map { assignment(*_1) }

    assert_equal [{ "@c" => "a.rb:8" }, nil, { ["::Shelf", "@b"] => "a.rb:6", ["::Shelf::Row", "@h"] => "a.rb:13" }], writes.sets(said, [])
  end

  def test_a_row_says_one_write_of_its_line
    text = "class Shelf\n  def fill = (@a = 1; case 1; in Integer then @a = 's'; end)\nend\n"
    writes = Sigfactory::UnsaidWrites.new({ "a.rb" => text })
    assert_equal({ ["::Shelf", "@a"] => "a.rb:2" }, writes.sets([assignment(2, "@a")], []).last)
    assert_empty writes.sets([assignment(2, "@a"), assignment(2, "@a")], []).last
  end

  def test_says_nothing_of_a_file_the_checker_did_not_answer_for
    assert_equal [{}, nil, {}], Sigfactory::UnsaidWrites.new({ "a.rb" => TEXT }).sets([], ["a.rb"])
  end
end
