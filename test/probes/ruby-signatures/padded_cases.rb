# frozen_string_literal: true

# A write past the end pads the gap with nil, even with a fill length of zero.
writes = ['insert(3, "b")', 'insert(4, "b", "c")', 'fill("b", 3, 1)', 'fill("b", 3, 0)',
          'fill("b", 4..5)', 'fill("b", 3...5)', 'fill(3, 2) { "b" }', 'fill(3..4) { "b" }']
forms = ['["a"].%s', 'xs = ["a"]; xs.%s', 'xs = ["a"]; xs.%s; xs']
bodies = writes.product(forms).map { |write, form| form % write }
bodies.concat(['["a"].fill("b")', '["a"].push("b")', '["a"].unshift("b")', '["a"].reverse'])
source = "class Shelf\n" + bodies.each_with_index.map { |text, i| "  def items_#{i}; #{text}; end\n" }.join + "end\n"
CASES = bodies.each_with_index.map { |text, i| [text, source, "Shelf.new.items_#{i}", "Shelf#items_#{i}"] }.freeze
