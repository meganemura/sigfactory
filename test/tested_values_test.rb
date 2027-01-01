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

      def other_branch
        order = Order.first!
        if order.line_items.empty?
          clear(order)
        else
          line = order.line_items.first
          line.sku.to_s + line.id.to_s
        end
        return if order.line_items.empty?

        if ENV["A"]
          clear(order)
          order.line_items.first.sku # wrong
        else
          order.line_items.first.sku
        end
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
        lines.first.sku if lines.any? && lines.delete_all # wrong
        if lines.any?
          lines.map(&:sku)
          lines.each { |line| line.destroy }
          lines.first.sku # wrong
        end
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

      # A method that raises on a nil came back.
      def handed
        uri = ::URI.parse(ENV["A"]) # wrong
        puts ENV["A"].size, uri
        Integer(ENV["B"])
        puts ENV["B"].size if uri
        day = Date.parse(ENV["C"]) rescue nil # wrong
        puts ENV["C"].size, day # wrong
        Integer(ENV["D"], exception: false)
        puts ENV["D"].size # wrong
        Integer(ENV["E"]) if uri
        puts ENV["E"].size # wrong
        Integer(ENV["F"])
        ENV.delete("F")
        puts ENV["F"].size # wrong
        URI.parse(ENV["G"])
        puts ENV["G"].size # wrong
        Integer(ENV["B"])
        puts ENV["B"].szie # wrong
        size = DateTime.parse(ENV["H"]) # wrong
        puts ENV["H"].size, size
        order = Order.first!
        order = Order.find(Integer(order.note))
        puts order.note.size # wrong

      end

      
      class URI
        def self.parse(text) = text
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

      # A local that is written once, from a list that the line above says
      # holds something.
      def longest
        counts = { "a" => 1 }.to_h { |word, count| [word.to_s, count + 1] }
        words = ["a"].map(&:to_s)
        return "none" if counts.empty? || words.none?

        top = counts.max_by { |_, count| count }
        first = words.min
        first.upcase + top.first + words.max_by(&:size).upcase
      end

      def shortest
        counts = { "a" => 1 }.to_h { |word, count| [word.to_s, count + 1] }
        top = counts.max_by { |_, count| count }
        return "none" if counts.empty?

        low = counts.min_by { |_, count| break if count > 1 }
        low.first # wrong
        high = counts.max_by { |_, count| count }
        high.frist # wrong
        top.first # wrong
      end

      def twice
        words = ["a"].map(&:to_s)
        return if words.empty?

        first = words.min
        first = words.find { |word| word == "b" } if words.size > 1
        first.upcase # wrong
        last = words.max
        [nil, "a"].each { |last| last.upcase } # wrong
        last.upcase
        words.clear
        gone = words.max_by(&:size)
        gone.upcase # wrong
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

  # A key that the database checks names a row wherever a query gives it. One
  # that code wrote may name none, and a record that code holds may have such
  # a key.
  KEYS = <<~'RUBY'
    class Tray
      def fresh
        Receipt.limit(3).each { |one| puts one.order.status if one.order_id }
        Receipt.where(paid: true).map { |one| one.order_id.present? ? one.order.status : "" }
        Receipt.find_each do |one|
          puts one.paid
          next if one.order_id.nil?

          puts one.order.status
        end
        Receipt.find_each { |one| puts one.order.placed_on if one.order_id } # wrong
        Receipt.order(:id).each do |one|
          next unless one.order_id

          puts format("%s", one.order.status), one.order.customer.try(:email)
          Integer(one.order.status)
          puts one.order.status.to_s.split[0..10].join(" ")
        end
        Receipt.order(:id).each do |one|
          next unless one.order_id

          one.order_id = nil
          puts one.order.status # wrong
        end
      end

      def unsure(kept)
        Receipt.limit(3).each { |one| puts one.order.status } # wrong
        Receipt.limit(3).each { |one| puts one.order.status if one.coupon_id } # wrong
        Receipt.limit(3).each { |one| puts one.coupon.code if one.coupon_id } # wrong
        Receipt.limit(3).each { |one| puts one.order.status unless one.order_id } # wrong
        Receipt.limit(3).each { |one| puts one.order&.coupon.code if one.order_id } # wrong
        Receipt.find_each { |one| one.order.destroy! if one.order_id } # wrong
        Receipt.find_each { |one| one.order.summary if one.order_id } # wrong
        Receipt.find_each { |one| one.order.reject if one.order_id } # wrong
        Receipt.find_each { |one| Clearing.perform_now(one.order.id) if one.order_id } # wrong
        Receipt.find_each { |one| kept.call(one.order.id) if one.order_id } # wrong
        Receipt.find_each { |one| { 1 => Receipt.new(order_id: 9) }.each { |two, one| puts two, one.order.status if one.order_id } } # wrong
        Receipt.find_each do |one|
          next unless one.order_id

          puts one.order.status # wrong
          one.order.line_items.each(&:destroy) # wrong
        end
        kept.each { |one| puts one.order.status if one.order_id }
        Receipt.select(:id).limit(3).each { |one| puts one.order.status if one.order_id } # wrong
        Receipt.limit(3).each { |one| puts one.order.status if one.order_id && renumber(one) } # wrong
        list = Receipt.limit(3)
        list.each { |one| puts one.order.status if one.order_id } # wrong
        Receipt.limit(3).each do |one|
          one.order_id = 7
          puts one.order.status if one.order_id # wrong
        end
        Receipt.limit(3).each do |one|
          renumber(one)
          puts one.order.status if one.order_id # wrong
        end
        Receipt.limit(3).each do |one|
          2.times do
            puts one.order.status if one.order_id # wrong
            one.order_id = 9
          end
        end
        Receipt.limit(3).each do |one|
          one = Receipt.new(order_id: 9)
          puts one.order.status if one.order_id # wrong
        end
        Receipt.new(order_id: 9).then { |one| puts one.order.status if one.order_id } # wrong
        Receipt.find_or_initialize_by(order_id: 9).tap { |one| puts one.order.status if one.order_id } # wrong
      end

      private

      def reject = Order.first!.destroy!

      def renumber(one)
        one.order_id = 9
      end
    end
  RUBY

  def test_a_key_that_the_database_checks_settles_its_association
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      schema = File.join(dir, "db/schema.rb")
      File.write(schema, File.read(schema).sub(/^end\n\z/, <<~RUBY))
          create_table "receipts", force: :cascade do |t|
            t.integer "order_id"
            t.integer "coupon_id"
            t.boolean "paid", null: false, default: false
          end

          add_foreign_key "receipts", "orders"
        end
      RUBY
      File.write(File.join(dir, "app/models/receipt.rb"), "class Receipt < ApplicationRecord\n  belongs_to :order, optional: true\n  belongs_to :coupon, optional: true\nend\n")
      File.write(File.join(dir, "app/models/tray.rb"), KEYS)
      output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "bin/rails", "db:schema:load", chdir: dir, unsetenv_others: true)
      assert status.success?, output
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/tray.rb")
      lines = KEYS.lines
      assert_equal lines.each_index.select { lines[_1].include?("# wrong") }.map { [_1 + 1, lines[_1].strip] },
                   out.scan(/tray\.rb:(\d+):\d+: \[error\]/).map { [Integer(_1[0]), lines[Integer(_1[0]) - 1].strip] }.uniq, out + err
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
    refute settled.call("::Set[::String]", "Set[**{}].first.size", reached: "::Enumerable#first")
    assert settled.call("::Set[::String]", "Set['x', **{}].first.size", reached: "::Enumerable#first")
    assert settled.call("::Array[::String]", "puts list.first.size if list.size > 0\n")
    ["::Array[(::String | nil)]", "::Array[::String?]", "::Array[untyped]", "::Hash[::String, ::String]", nil].each { refute settled.call(_1), _1 }
    refute settled.call("::Array[::String]", "puts list.first.size if list.empty?\n")
    refute settled.call("::Array[::String]", "list.clear && list.first.size if list.any?\n")
    refute settled.call("::Array[::String]", "return if list.first&.!\nputs list.first.size\n")
    refute settled.call("::Array[::String]", defines: true)
    top = ->(type, text) { settled.call(type, "return if list.empty?; #{text}", name: "max", reached: "::Enumerable#max") } #: ^(String?, String) -> bool
    assert top.call("::Array[::String]", "top = list.max; top.size")
    assert top.call("::Hash[::Symbol, ::String]", "top = list.max; [1].each { top.size }")
    refute top.call("::Array[::String]", "top = list.max; top = nil if list.one?; top.size")
    refute top.call("::Array[::String]", "top = list.max; [nil].each { |top| top.size }")
    refute top.call("::Array[::String]", "top = list.max if list.one?; top.size")
    refute top.call("::Array[::String]", "list.clear; top = list.max; top.size")
    refute top.call("::Array[::String]", "top = list.max { break }; top.size")
    refute top.call("::Array[::String]", "top = list.max(2); top.size")
    refute top.call("::Array[(::String | nil)]", "top = list.max; top.size")
    price = ->(type, text) { settled.call(type, text, name: "[]", reached: "::Hash#[]") } #: ^(String?, String) -> bool
    assert price.call("::Hash[::Symbol, ::String]", "puts list[:a].size if list.key?(:a)\n")
    refute price.call("::Hash[::Symbol, ::String]", "puts list[:a].size if list.key?(:b)\n")
    refute price.call("::Hash[::Symbol, (::String | nil)]", "puts list[:a].size if list.key?(:a)\n")
    refute price.call("::Hash[::Symbol, ::String]", "list.delete(:a) && list[:a].size if list.key?(:a)\n")
  end

  # The first part of a split is there where a later one is, and a reader of
  # a URI gives the same value twice.
  def test_parts_of_a_split_and_of_an_address
    good = ["name, value = line.split(\"=\", 2)\n  name.upcase + value if value", "name, _, last = line.split(\"=\")\n  return unless last\n  name.upcase", "uri = URI.parse(line)\n  uri.user ? \"a\" + uri.user : \"\"", "uri = URI(line)\n  uri.query.size if uri.query && uri.host"]
    bad = ["name, value = line.split(\"=\", 2)\n  name.upcase", "name, value = line.split(\"=\", 2)\n  value.upcase if name", "name, value = line.split(\"=\", 2)\n  name.upcaes if value", "name, value = line.split(\"=\", 2)\n  name = nil if value == \"a\"\n  name.upcase if value",
           "name, value = line.split(\"=\", 2)\n  value = line\n  name.upcase if value", "uri = URI.parse(line)\n  uri.user ? \"a\" + uri.password : \"\"", "uri = URI.parse(line)\n  if uri.query\n    uri.query = nil\n    uri.query.size\n  end", "uri = URI.parse(line)\n  uri.query.szie if uri.query"]
    assert_equal (good.size...(good.size + bad.size)).to_a, refused(good + bad)
  end

  # Ruby keeps the cause of an error, which nothing writes again.
  def test_the_cause_of_an_error
    good = ["given.cause ? given.cause.backtrace : []", "return unless given.cause\n  given.cause.message.size"]
    bad = ["given.cause.message", "given.cause ? given.cause.mesage : 1", "given = IOError.new if given.cause\n  given.cause.message"]
    assert_equal (good.size...(good.size + bad.size)).to_a, refused((good + bad).map { "given = StandardError.new(line)\n  #{_1}" })
  end

  private

  # The places of the bodies that a check refuses, each with a String in line.
  def refused(bodies)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = bodies.each_with_index.map { |body, at| "def m#{at}(given)\n  line = \"\#{given}\"\n  #{body}\nend\n" }
      starts = defs.each_with_object([3]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }", "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "require \"uri\"\nclass Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
    end
  end
end
