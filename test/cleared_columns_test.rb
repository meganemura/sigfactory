# frozen_string_literal: true

require "test_helper"

# A nil that a model's writer keeps in a column only until the next lines
# give it a value. A line marked wrong keeps its refusal.
class ClearedColumnsTest < Minitest::Test
  ITEM = <<~'RUBY'
    class LineItem < ApplicationRecord
      belongs_to :order

      def first_sku=(text)
        self.sku = nil
        self.quantity = nil

        if (item = LineItem.find_by(sku: text))
          self.sku = item.sku
          self.quantity = item.quantity
        end
      end

      def other=(text)
        self.sku = nil # wrong
        self.quantity = nil
        self.quantity = text.size
      end

      def stays
        self.quantity = nil # wrong
        self.sku = "a"
      end

      def saved
        self.quantity = nil # wrong
        self.quantity = 1 if save!
      end

      def typed(text)
        self.quantity = nil
        self.quantity = "#{text}" # wrong
      end

      def another(item)
        item = LineItem.first!
        item.quantity = nil # wrong
        item.quantity = 1
      end

      def twice
        self.quantity = nil # wrong
        self.quantity = nil # wrong
      end

      def later
        self.quantity = nil # wrong
        puts sku
        self.quantity = 1
      end
    end
  RUBY

  def test_a_column_that_is_cleared_before_it_is_written
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/line_item.rb"), ITEM)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/line_item.rb")
      lines = ITEM.lines
      assert_equal lines.each_index.select { lines[_1].include?("# wrong") }.map { [_1 + 1, lines[_1].strip] },
                   out.scan(/line_item\.rb:(\d+):\d+: \[error\]/).map { [Integer(_1[0]), lines[Integer(_1[0]) - 1].strip] }.uniq, out + err
    end
  end
end
