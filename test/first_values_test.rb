# frozen_string_literal: true

require "test_helper"

# A local hash or list that a def writes out and then changes, or whose keys
# hold values of several classes, and a local that a block or a rescue writes
# again. Ruby runs each line that is not marked;
# the marked ones raise, or say another type than a person wrote there.
class FirstValuesTest < Minitest::Test
  SLIPS = <<~'RUBY'
    class Slip
      def options(list)
        options = { count: 0, limit: nil, title: "Orders" }
        options[:limit] = 3
        options[:limit] + 1
        options[:count] += 1
        list.each { options[:count] += 1 }
        options.store(:limit, 4)
        options.merge!(limit: 5, page: 1)
        options[:page] + options[:count]
        options[:title].upcase
      end

      def slips
        options = { count: 0, limit: nil, title: "Orders" }
        options[:limit] = 3
        options[:title].upcsae # wrong
        options[:count].upcase # wrong
        options.lenght # wrong
        options[:limit] + 1
      end

      def unset
        options = { count: 0, limit: nil }
        options[:limit].succ # wrong
        options[:count].succ
      end

      def nested
        rows = { order: { total: 1, note: "late" }, title: "Orders", names: ["a"] }
        rows[:order][:total] + 1
        rows[:order][:note].upcase
        rows[:names] << 1
      end

      def behind
        rows = { order: { total: 1, note: "late" }, title: "Orders" }
        rows[:order][:note].upcsae # wrong
      end

      def record
        parts = { order: Order.new, title: "Orders" }
        parts[:order].note
        parts[:order].ntoe # wrong
        parts[:title].size
      end

      def lists
        list = [1]
        list << "two"
        list.push(:three, nil)
        list += ["four"]
        list.last.upcase
        list.frist # wrong
      end

      def any(key, value)
        params = { page: 1 }
        params[key] = value
        params["q"] = "tea"
        params["q"].upcase
        fill(params, 1) # wrong
      end

      def fill(params) = params

      def found
        found = nil
        Order.find_each { |order| found = order if order.note }
        found.total # wrong
        found&.total
        return unless found

        found.total
      end

      def last(list)
        last = nil
        Order.find_each { |order| last = order }
        return if last.nil?

        last.ttoal # wrong
      end

      def kept(list)
        error = nil
        begin
          list.size
        rescue NameError => e
          error = e
        end
        puts error&.message
        raise error if error
      end

      def sum(orders)
        sum = 0
        sum.upcase # wrong
        orders.each { |order| sum = order.sum }
        sum.upcase
      end

      def signed
        rows = { a: 1 } #: Hash[Symbol, Integer]
        rows[:b] = "two" # wrong
      end
    end
  RUBY

  def test_a_key_holds_what_the_def_gives_it
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/slip.rb"), SLIPS)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/slip.rb")
      lines = SLIPS.lines
      assert_equal lines.each_index.select { lines[_1].include?("# wrong") }.map { [_1 + 1, lines[_1].strip] },
                   out.scan(/slip\.rb:(\d+):\d+: \[error\]/).map { [Integer(_1[0]), lines[Integer(_1[0]) - 1].strip] }.uniq, out + err
    end
  end
end
