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
    assert may.call("Type `::URI` does not have method `origin`")
    refute may.call("Type `singleton(::URI)` does not have method `origin`")
    refute may.call("Type `::URI` does not have method `origin`", "app/models/order.rb")
    refute may.call("Type `(::Order | ::Coupon)` does not have method `total`")
    refute may.call("Cannot pass a value of type `(::Order | nil)` as an argument of type `::Order`")
    assert may.call("Cannot pass a value of type `((::Order & ::Order::_Unsaved) | nil)` as an argument of type `::Sigfactory::_Needs_note`")
    refute may.call("Cannot pass a value of type `(::Order | ::Coupon)` as an argument of type `::Sigfactory::_Needs_note`")
  end

  # A parameter with no other type says what its method calls on it, so a nil
  # raises there. The checker speaks of it only behind another nil.
  def test_a_nil_given_to_a_method_that_calls_it
    text = <<~RUBY
      require "test_helper"

      class HandedTest < ActiveSupport::TestCase
        def enter(order) = puts(order.note)
        def price(order) = puts(order.note, order.title)
        def named(order:) = puts(order.note)
        def order = Order.create

        test("right") { enter order.coupon.orders.first }
        test("named") { named(order: order.coupon.orders.first) }
        test("misspelled") { price order.coupon.orders.first }
      end
    RUBY
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = true\n", mode: "a")
      File.write(File.join(dir, "test/handed_test.rb"), text)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/handed_test.rb")
      assert_equal [text.lines.index { _1.include?('"misspelled"') } + 1], out.scan(/handed_test\.rb:(\d+):/).map { Integer(_1[0]) }.uniq, out + err
    end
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

          test "a value that is asked for its class" do
            links = JSON.parse(File.read("links.json"))
            assert links.any? { |link| link.is_a?(URI) && link.origin == "https://shop.example" }
            assert links.none? { |link| link.is_a?(URI) && link.orign == "https://shop.example" }
          end

          test "a nil behind another one" do
            link = JSON.parse(File.read("links.json")).first
            assert link.is_a?(URI) && File.exist?(link.path)
            assert_equal 3, Order.first.total
          end

          test "a nil that a local carries on" do
            link = JSON.parse(File.read("links.json")).first
            path = link.path if link.is_a?(URI)
            assert File.exist?(path)
            assert_equal 3, Order.first.total
          end
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "app/services"))
      File.write(File.join(dir, "app/services/first_order.rb"), "class FirstOrder\n  def total = Order.first.total\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.filter_map { _1[/\A\S*?(\w+\.rb:\d+):/, 1] if _1.match?(/first_order/) }.uniq
      assert_equal %w[first_order.rb:2 first_order_test.rb:9 first_order_test.rb:13 first_order_test.rb:22 first_order_test.rb:26 first_order_test.rb:32 first_order_test.rb:37 first_order_test.rb:43], found, out + err
      # What went is counted, and listed on demand. The address of line 17 is
      # written out, so its path is there and nothing is left to the test.
      assert_includes err, "left 5 calls that may be on nil to the tests that make them; sigfactory assumed lists them"
      _, out, err = Shop.sigfactory(dir, "assumed")
      assert_equal %w[5 18 31 38 45], out.lines.filter_map { _1[/first_order_test\.rb:(\d+):/, 1] }, out + err
      assert_includes err, "5 calls that may be on nil left to the tests"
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
