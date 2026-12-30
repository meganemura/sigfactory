# frozen_string_literal: true

require "test_helper"

# The nil that a test answers for itself: the rule on texts alone, and the
# check of a booted shop.
class TestNilsTest < Minitest::Test
  def written(text, *places, path: "test/a.rb")
    rows = places.map do |line, column, name|
      Sigfactory::Diagnostic.new(path:, line:, column:, severity: "error", id: "Ruby::NoMethod", message: "Type `(::Order | nil)` does not have method `#{name}`",
                                 model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    end
    Sigfactory::TestNils.new(text, rows).written
  end

  def test_the_nil_is_ruled_out_of_the_receiver
    assert_equal "(orders.first||raise).total", written("orders.first.total", [1, 13, "total"])
    assert_equal "注文 = (orders\n  .first||raise)\n  .total + 1", written("注文 = orders\n  .first\n  .total + 1", [3, 3, "total"])
    assert_equal "((orders.first||raise).customer||raise).name", written("orders.first.customer.name", [1, 13, "customer"], [1, 22, "name"])
    assert_equal "(a||raise).x((b||raise).y)", written("a.x(b.y)", [1, 2, "x"], [1, 6, "y"])
    assert_nil written("orders.first.total", [1, 13, "size"])
    assert_equal "(orders.first||raise)[1] = 2", written("orders.first[1] = 2", [1, 16, "[]="])
  end

  def test_a_writer_can_be_reported_at_the_equal_sign_or_at_its_name
    text = "order.note = value"
    [6, 11].each do |column|
      assert_equal "(order||raise).note = value", written(text, [1, column, "note="])
    end
    assert_nil written(text, [1, 11, "other="])
    assert_nil written("order&.note = value", [1, 12, "note="])
    assert_nil written(text, [1, 11, "note="], path: "app/order.rb")
  end

  def test_the_check_rechecks_the_writer_on_a_nullable_receiver
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/order_writer_test.rb"), <<~RUBY)
        require "test_helper"
        class OrderWriterTest < ActiveSupport::TestCase
          test "writes" do
            order = Order.first
            order.note = "sent"
            order.nte = "sent"
            order.note = 42
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/order_writer_test.rb")
      assert_equal %w[6 7], out.lines.filter_map { _1[/order_writer_test\.rb:(\d+):/, 1] }.uniq, out + err
      assert_match(/nte=/, out)
    end
  end

  # The checker's second reading brings a refusal on the line `now`. The first
  # call's own stays where its value may reach that line.
  def gone?(text, now:)
    row = ->(line, name) do
      Sigfactory::Diagnostic.new(path: "test/a.rb", line:, column: text.lines[line - 1].index(".#{name}") + 1, severity: "error", id: "Ruby::NoMethod",
                                 message: "Type `(::Order | nil)` does not have method `#{name}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    end
    first = row.call(text.lines.index { _1.include?(".first") } + 1, "first")
    Sigfactory::TestNils.new(text, [first]).gone([first], [row.call(now, "now")]) == [first]
  end

  def test_a_new_refusal_keeps_the_ones_whose_value_may_reach_it
    assert gone?("if a.first\n  1\nend\nb.now\n", now: 4)
    assert gone?("a.first\nb.now\n", now: 2)
    assert gone?("def x\n  b.now\n  put(a.first)\n  3\nend\n", now: 2)
    refute gone?("b = a.first\nb.now\n", now: 2)
    refute gone?("if (b = a.first)\n  b.now\nend\n", now: 2)
    refute gone?("a.first.now\nc\n", now: 1)
    refute gone?("c = if d\n  a.first\nend\nc.now\n", now: 4)
    refute gone?("d do\n  b.now\n  a.first\nend\n", now: 2)
    refute gone?("a.first => b\nb.now\n", now: 2)
    refute gone?("[a.first, (b = 1)]\nb.now\n", now: 2)
  end

  def other(line, column, message)
    Sigfactory::Diagnostic.new(path: "test/a.rb", line:, column:, severity: "error", id: "Ruby::A", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
  end

  EACH = "Cannot pass a value of type `::Proc` as a block-pass-argument of type `^((::Order | nil)) -> T(%d)`"

  def test_the_nil_is_ruled_out_of_the_elements_and_of_a_number_taken_away
    each = other(1, 11, format(EACH, 3))
    assert_equal "[a, b].map{|given__|(given__||raise).touch}", Sigfactory::TestNils.new("[a, b].map(&:touch)", [each]).written
    assert_nil Sigfactory::TestNils.new("[a, b].map(&:+)", [each]).written
    assert_nil Sigfactory::TestNils.new("[a,nil].map(&:to)", [each]).written
    assert_nil Sigfactory::TestNils.new("[a, b].map(&touch)", [each]).written
    minus = other(1, 4, "Cannot find compatible overloading of method `-` of type `::Float`")
    given = Sigfactory::TestNils.new("ok (now - started), 2", [minus])
    assert_equal "ok (now - (started||raise)), 2", given.written
    assert_equal "ok (now - (started).given_at_1_4__), 2", given.asking
    assert_equal [minus], given.counted([other(1, 21, "Type `(::Float | nil)` does not have method `given_at_1_4__`")])
    assert_empty given.counted([other(1, 21, "Type `nil` does not have method `given_at_1_4__`")])
    assert_empty given.counted([other(1, 21, "Type `::String` does not have method `given_at_1_4__`")])
  end

  def test_a_new_number_for_an_unsolved_type_is_no_new_refusal
    text = "d do\n  [a, b].map(&:nme)\n  a.now\nend\n"
    now = Sigfactory::Diagnostic.new(path: "test/a.rb", line: 3, column: 4, severity: "error", id: "Ruby::NoMethod", message: "Type `(::Order | nil)` does not have method `now`",
                                     model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    left = other(2, 13, format(EACH, 3))
    assert_equal [now], Sigfactory::TestNils.new(text, [now]).gone([now, left], [other(2, 13, format(EACH, 9))])
    assert_empty Sigfactory::TestNils.new(text, [now]).gone([now, left], [other(2, 13, "Type `::Order` does not have method `nme`")])
  end

  # The locals that a block writes, and the elements of a list of them. The
  # marked lines are wrong for the value that is no nil, or read the nil.
  HELD = <<~RUBY
    require "test_helper"

    class HeldTest < ActiveSupport::TestCase
      test "taken apart" do
        first, second, third = Order.order(:id).to_a
        assert_equal [3, 3], [first, second].map(&:total)
        [third, first].each(&:touch)
        assert_equal "aki", third.customer.name
      end

      test "taken apart, misspelled" do
        first, second = Order.order(:id).to_a
        [first, second].each(&:tuoch) # wrong
      end

      test "written in a block" do
        order = nil
        started = nil
        assert_difference -> { Order.count } do
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          order = regular.orders.create!(total: 3)
        end
        assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
        assert_equal "aki", order.reload.customer.name
      end

      test "written in a block of a block" do
        [1, 2].each do |id|
          order = nil
          assert_nothing_raised { order = Order.find(id) }
          assert order.reload.total
        end
      end

      test "written in a block, misspelled" do
        order = nil
        label = nil
        assert_nothing_raised do
          order = Order.first!
          label = "late"
        end
        order.reolad # wrong
        3.5 - label # wrong
      end

      test "read before the block" do
        order = nil
        order.reload # wrong
        assert_nothing_raised { order = Order.first! }
      end

      test "behind the block, from a value with no type" do
        row = nil
        assert_nothing_raised do
          row.fetch("total") # wrong
          row = JSON.parse('{"total": 3}')
        end
        row.fetch("total")
      end

      test "nil again behind an untyped value" do
        row = nil
        assert_nothing_raised { row = JSON.parse("{}") }
        row = nil
        row.fetch("total") # wrong
      end

      test "a list that grows" do
        names = ["first"]
        names << "second"
        names.fetch(0).upcsae # wrong
      end

      test "a misspelled name for a hash" do
        [Order.first!].to_h { |order| [order.id, order.note] }.each_value(&:upcase)
        [Order.first!].to_h { |order| [order.id, order.note] }.each_value(&:upcsae) # wrong
      end

      test "another local of the name" do
        order = nil
        finder = Class.new { define_method(:call) { order = Order.first! } }
        finder.new.call
        order.reload # wrong
      end

      test "a lambda" do
        order = nil
        find = -> { order = Order.first! }
        order.reload # wrong
        find.call
      end

      test "nil given on" do
        started = nil
        before = started
        assert_nothing_raised { started = 1.5 }
        3.5 - started
        3.5 - before # wrong
      end

      test "never written" do
        order = nil
        started = nil
        order.reload # wrong
        3.5 - started # wrong
        3.5 - false # wrong
      end

      test "misspelled where it is written" do
        started = nil
        assert_nothing_raised { strated = 1.5 }
        3.5 - started # wrong
      end

      test "nil again behind the block" do
        order = nil
        started = nil
        3.5 - started # wrong
        assert_nothing_raised { order = Order.first! }
        assert_nothing_raised { started = 1.5 }
        order = nil
        order.reload # wrong
        3.5 - started
      end

      test "read in the block ahead of the write" do
        order = nil
        assert_nothing_raised do
          order.reload # wrong
          order = Order.first!
        end
      end
    end
  RUBY

  def test_the_check_follows_a_local_that_a_block_of_the_test_writes
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/held_test.rb"), HELD)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/held_test.rb")
      wrong = HELD.lines.each_index.select { HELD.lines[_1].include?("# wrong") }.map { _1 + 1 }
      assert_equal wrong, out.lines.filter_map { _1[/held_test\.rb:(\d+):/, 1]&.to_i }.uniq, out + err
    end
  end

  def test_which_refusals_a_test_answers_for
    may = lambda do |message, path = "test/models/order_test.rb"|
      Sigfactory::TestNils.may?(Sigfactory::Diagnostic.new(path:, line: 1, column: 0, severity: "error", id: "Ruby::NoMethod", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil))
    end
    said = "Type `(::Order | nil)` does not have method `total`"
    assert may.call(said)
    assert may.call("Type `(nil | ::Order)` does not have method `total`")
    assert may.call(said, "spec/models/order_spec.rb")
    refute may.call(said, "app/models/order.rb")
    refute may.call(said, "test/mailers/previews/order_preview.rb")
    refute may.call("Type `nil` does not have method `total`")
    assert may.call("Type `(::URI::FTP | ::URI::HTTP)` does not have method `origin`")
    refute may.call("Type `(::Order | ::Coupon)` does not have method `total`")
    assert may.call("Cannot pass a value of type `::Proc` as a block-pass-argument of type `^((::Order | nil)) -> void`")
    assert may.call("Cannot pass a value of type `::Proc` as a block-pass-argument of type `^((nil | ::Order)) -> T(3)`")
    refute may.call("Cannot pass a value of type `::Proc` as a block-pass-argument of type `^((::Order | nil)) -> void`", "app/models/order.rb")
    refute may.call("Cannot pass a value of type `::Proc` as a block-pass-argument of type `^(::Order) -> void`")
    refute may.call("Cannot pass a value of type `::Proc` as a block-pass-argument of type `^((::Order | nil), ::Integer) -> void`")
    counts = ->(message, path = "test/a.rb") { Sigfactory::TestNils.counts?(other(1, 0, message).with(path:)) }
    assert counts.call("Cannot find compatible overloading of method `-` of type `::Float`")
    refute counts.call("Cannot find compatible overloading of method `-` of type `::Float`", "app/models/order.rb")
    refute may.call("Cannot pass a value of type `::Proc` as a block-pass-argument of type `^((::Order | nil), (::Integer | nil)) -> void`")
    refute counts.call("Cannot find compatible overloading of method `==` of type `::Float`")
    refute counts.call("Cannot find compatible overloading of method `+` of type `::String`")
    refute may.call("Cannot pass a value of type `(::Order | nil)` as an argument of type `::Order`")
  end

  def test_the_check_reads_the_shops_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/first_order_test.rb"), <<~RUBY)
        require "test_helper"

        class FirstOrderTest < ActiveSupport::TestCase
          test "a call on what the test made" do
            assert_equal 3, Order.first.total
          end

          test "a misspelled method on it" do
            Order.first.totle
          end

          test "a misspelled method behind it" do
            Order.first.customer.nmae
          end

          test "the address of a page" do
            assert_equal "/a", URI.parse("https://shop.example/a").request_uri
            assert_equal "https://shop.example", URI.join("https://shop.example", "/a").origin
          end

          test "a misspelled part of it" do
            URI.parse("https://shop.example/a").reqest_uri
          end

          test "a nil given to a method" do
            LineItem.new(sku: Customer.first&.email)
          end
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "app/services"))
      File.write(File.join(dir, "app/services/first_order.rb"), "class FirstOrder\n  def total = Order.first.total\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.filter_map { _1[/\A\S*?(\w+\.rb:\d+):/, 1] if _1.match?(/first_order/) }.uniq
      assert_equal %w[first_order.rb:2 first_order_test.rb:9 first_order_test.rb:13 first_order_test.rb:22 first_order_test.rb:26], found, out + err
      # What went is counted, and listed on demand. The address of line 17 is
      # written out, so its path is there and nothing is left to the test.
      assert_includes err, "left 2 calls that may be on nil to the tests that make them; sigfactory assumed lists them"
      _, out, err = Shop.sigfactory(dir, "assumed")
      assert_equal %w[5 18], out.lines.filter_map { _1[/first_order_test\.rb:(\d+):/, 1] }, out + err
      assert_includes err, "2 calls that may be on nil left to the tests"
    end
  end

  # Outside the tests, a nil that the lines above the call rule out goes, and
  # what else is wrong with the call stays.
  def test_a_misspelled_call_behind_a_settled_value_stays
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/services"))
      File.write(File.join(dir, "app/services/settled_values.rb"), <<~RUBY)
        class SettledValues
          def right(url, order)
            uri = URI.parse(url)
            `ls`
            raise unless $?.success?
            order.note = "Sent"
            order.note << "!"
            uri.host.present? && uri.path.length
          end

          def misspelled(url, order)
            uri = URI.parse(url)
            `ls`
            raise unless $?.succes?
            order.note = "Sent"
            order.note.lenght
            uri.host.present? && uri.path.lenght
          end
        end
      RUBY
      File.write(File.join(dir, "sig/settled_values.rbs"), "class SettledValues\n  def right: (String, Order) -> untyped\n  def misspelled: (String, Order) -> untyped\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[14 16 17], out.lines.filter_map { _1[/settled_values\.rb:(\d+):/, 1] }, out + err
    end
  end
end
