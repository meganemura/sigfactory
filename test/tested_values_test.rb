# frozen_string_literal: true

require "test_helper"

# A value that the code tests right before it reads it again. A line marked
# wrong may raise on a nil, or names a method that nothing answers; each other
# one is right, since the test in front of it settles the value.
class TestedValuesTest < Minitest::Test
  DESK = <<~'RUBY'
    class Desk
      def relations
        order = Order.first!
        lines = order.line_items
        lines.first.sku if lines.any?
        lines.last.sku unless lines.empty?
        lines.last.sku if lines.size > 0 && order.persisted?
        order.line_items.first.sku if order.line_items.first
        order.line_items.first.sku if order.line_items.count.positive?
        lines.first.suk if lines.any? # wrong
        lines.first.sku if lines.empty? # wrong
        lines.first.sku if lines.size > -1 # wrong
        lines.first.sku if order.line_items.where(sku: "a").any? # wrong
        lines.find_by(sku: "b").sku if lines.any? # wrong
        lines.any? || lines.first.sku # wrong
      end

      def none
        order = Order.first!
        return if order.line_items.none?

        order.line_items.first.sku
      end

      def between
        order = Order.first!
        if order.line_items.any?
          puts order.line_items.size
          order.line_items.first.sku
          order.line_items.first.destroy
          order.line_items.first.sku # wrong
        end
        return unless order.line_items.any?

        clear(order)
        order.line_items.first.sku # wrong
      end

      def again
        lines = Order.first!.line_items
        return unless lines.any?

        lines = Order.last!.line_items
        lines.first.sku # wrong
      end

      def later
        lines = Order.first!.line_items
        return unless lines.any?

        while lines.size < 9
          lines.first.sku # wrong
          lines.delete_all
        end
        3.times { lines.first.sku; lines.delete_all } # wrong
        -> { lines.first.sku } # wrong
      end

      def columns
        order = Order.first!
        order.placed_at.to_date if order.placed_at?
        order.placed_at.to_date if order.note? # wrong
        order.placed_at.to_dtae if order.placed_at? # wrong
        return unless order.placed_at?

        order.placed_at = nil
        order.placed_at.to_date # wrong
      end

      def calls
        ENV["A"].size if ENV["A"]
        ENV["A"].split(",") if ENV.key?("A")
        ENV["A"].present? ? ENV["A"].size : 0
        ENV["B"].size if ENV["A"] # wrong
        ENV["A"].size if ENV["A"].nil? # wrong
        text = Order.first!.note.to_s
        text[/a/].size if text[/a/]
        text.match(/a/)[0] if text.match(/a/)
        text[/a/].size if text[/b/] # wrong
        Order.first.note if Order.first
        queue = Order.order(:id)
        queue.take!.note if queue.any?
        queue.reload.first.note if queue.reload.first # wrong
      end

      def clear(order) = order.line_items.delete_all
    end
  RUBY

  def test_a_test_right_before_settles_the_value
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/desk.rb"), DESK)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/desk.rb")
      lines = DESK.lines
      assert_equal lines.each_index.select { lines[_1].include?("# wrong") }.map { [_1 + 1, lines[_1].strip] },
                   out.scan(/desk\.rb:(\d+):\d+: \[error\]/).map { [Integer(_1[0]), lines[Integer(_1[0]) - 1].strip] }.uniq, out + err
    end
  end

  # The app's Steepfile may leave the nil of `Array#first` out, so this asks
  # the rule itself.
  def test_a_pick_of_a_list_whose_type_holds_no_nil
    settled = lambda do |type, text = "puts list.first.size if list.any?\n", defines: false, name: "first", reached: "::Array#first"|
      call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name:, kind: "typed", receiver: "lvar", receiver_type: type, reached: [reached], arguments: [], keywords: {}, spread: nil, placed: nil)
      row = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: text.index("size"), severity: "error", id: "Ruby::NoMethod", message: "Type `(::String | nil)` does not have method `size`",
                                       model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
      Sigfactory::TestedValues.new([call], ->(_) { false }, ->(_) { false }, ->(_, _) { defines }) { "list = []; #{text}" }.given?(row.with(column: row.column + 11))
    end
    assert settled.call("::Array[::String]")
    assert settled.call("::Array[::String]", "puts list.first.size if list.size > 0\n")
    ["::Array[(::String | nil)]", "::Array[::String?]", "::Array[untyped]", "::Hash[::String, ::String]", nil].each { refute settled.call(_1), _1 }
    refute settled.call("::Array[::String]", "puts list.first.size if list.empty?\n")
    refute settled.call("::Array[::String]", "list.clear && list.first.size if list.any?\n")
    refute settled.call("::Array[::String]", defines: true)
    price = ->(type, text) { settled.call(type, text, name: "[]", reached: "::Hash#[]") } #: ^(String?, String) -> bool
    assert price.call("::Hash[::Symbol, ::String]", "puts list[:a].size if list.key?(:a)\n")
    refute price.call("::Hash[::Symbol, ::String]", "puts list[:a].size if list.key?(:b)\n")
    refute price.call("::Hash[::Symbol, (::String | nil)]", "puts list[:a].size if list.key?(:a)\n")
    refute price.call("::Hash[::Symbol, ::String]", "list.delete(:a) && list[:a].size if list.key?(:a)\n")
  end
end
