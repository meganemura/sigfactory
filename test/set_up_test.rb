# frozen_string_literal: true

require "test_helper"

# The reads of a test that follow the write of its class's `setup`: the rule
# on texts alone, and the check of a booted shop.
class SetUpTest < Minitest::Test
  def written(body, known: ["@order"])
    Sigfactory::SetUp.new("class OrderTest < ActiveSupport::TestCase\n#{body}end\n", ->(owner, name) { owner == "OrderTest" && known.include?(name) }).written
  end

  def in_class(body) = "class OrderTest < ActiveSupport::TestCase\n#{body}end\n"

  WRITE = "  def setup\n    @order = Order.new\n  end\n"

  def test_a_test_reads_what_setup_wrote
    opened = " _order = (@order || raise)"
    {
      "  test \"a\" do\n    @order.total\n  end\n" => "  test \"a\" do#{opened}\n    _order.total\n  end\n",
      "  def test_a\n    assert_equal \"注文\", @order.total\n  end\n" => "  def test_a#{opened}\n    assert_equal \"注文\", _order.total\n  end\n",
      "  test \"a\" do\n    assert_difference(\"Order.count\") { @order.save }\n    other { @order.save }\n    other.travel_to(1) { @order.save }\n    other.stub(:a, 1) { @order.save }\n    Time.stub(:now, 1) { @order.save }\n  end\n" =>
        "  test \"a\" do#{opened}\n    assert_difference(\"Order.count\") { _order.save }\n    other { @order.save }\n    other.travel_to(1) { @order.save }\n    other.stub(:a, 1) { @order.save }\n    Time.stub(:now, 1) { _order.save }\n  end\n"
    }.each do |body, expected|
      [WRITE, "  def setup\n    super\n    @order = Order.new\n  end\n"].each { assert_equal in_class(_1 + expected), written(_1 + body) }
    end
  end

  # The write may not have run, or the read is not the test's own.
  def test_other_reads_stay
    reads = "  test \"a\" do\n    @order.total\n  end\n"
    [
      "", "  def setup\n    @order = Order.new if ENV[\"A\"]\n  end\n", "  def setup\n    throw :a if ENV[\"A\"]\n    @order = Order.new\n  end\n",
      "  def setup\n    return if ENV[\"A\"]\n    @order = Order.new\n  end\n", "  def prepare\n    @order = Order.new\n  end\n", "  def self.setup\n    @order = Order.new\n  end\n",
      "  setup { @order = Order.new }\n", "  def teardown\n    @order = Order.new\n  end\n", "  prepend Late\n#{WRITE}"
    ].each { assert_nil written(_1 + reads), _1 }
    assert_nil written(WRITE + reads, known: [])
    [
      "  test(\"a\") { @order.total }\n", "  def go\n    @order.total\n  end\n", "  test \"a\" do\n    def @order.total = 1\n    other { @order }\n  end\n",
      "  test \"a\" do\n    _order = 1\n    @order.total\n  end\n", "  test \"a\" do\n    \"\#@order\"\n  end\n", "  it \"a\" do\n    @order.total\n  end\n"
    ].each { |body| body.include?("def @order") ? assert(!written(WRITE + body)&.include?("other { _order")) : assert_nil(written(WRITE + body), body) }
  end

  def test_what_a_text_may_do_to_the_order_of_setup_and_tests
    assert Sigfactory::SetUp.settled?([in_class(WRITE), "def test_a = 1\ndef setup_order = 2\ndefine_method(:setup_one) { 1 }\n"])
    ["def test(name) = 1", "def self.test(name) = 1", "def self.setup = 1", "skip_callback(:setup, :before)", "remove_instance_variable(:@order)", "def assert_difference(*) = 1", "def stub(*) = 1",
     "def self.travel_to(*) = 1", "alias_method :setup, :old", "undef_method :setup", "define_singleton_method(:test) { |name| name }"].each do |line|
      refute Sigfactory::SetUp.settled?([in_class(WRITE), line]), line
    end
  end

  # The refusals of a nil go, and each mistake stays.
  def test_the_check_reads_the_shops_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = true\n", mode: "a")
      File.write(File.join(dir, "test/set_up_orders_test.rb"), <<~RUBY)
        require "test_helper"

        class SetUpOrdersTest < ActiveSupport::TestCase
          def setup
            @bought = Order.new
            @paid = Order.new if ENV["PAID"]
            @gone = Order.new
            @late = Order.new
          end

          def teardown
            @gone = nil
          end

          test("on one line") { @bought.save! }

          test "a right call" do
            @bought.save!
            assert_no_difference("Order.count") { @bought.save! }
          end

          test "a misspelled call" do
            @bought.svae!
          end

          test "a write that may not run" do
            @paid.save!
          end

          test "a write of nil" do
            @gone.save!
          end

          test "a write by the class above" do
            @late.save!
          end
        end
      RUBY
      File.write(File.join(dir, "test/support/late.rb"), "class ActiveSupport::TestCase\n  def late = @late = nil\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/set_up_orders_test.rb")
      found = out.lines.filter_map { "#{_1[/_test\.rb:(\d+)/, 1]} #{_1[/`(\w+[!?]?)`/, 1]}" if _1.match?(/_test\.rb:\d+:/) }
      assert_equal ["15 save!", "23 svae!", "27 save!", "31 save!", "35 save!"], found, out + err
    end
  end
end
