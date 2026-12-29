# frozen_string_literal: true

# Moving or copying a type must not manufacture a gain in coverage.
require_relative "test_helper"
load File.expand_path("../bin/typing-origins", __dir__)

class TypingOriginsTest < Minitest::Test
  FILES = { "lib/cart.rb" => <<~RUBY }.freeze
    class Cart
      def store(item) = @item = item
      def read = @item
      def self.price = 1
    end
  RUBY

  def signatures(body, hand = nil)
    files = { "sigfactory/cart.rbs" => "class Cart\n#{body}\nend" }
    files["hand/cart.rbs"] = "class Cart\n#{hand}\nend" if hand
    files
  end

  def test_a_copy_and_a_place_only_inferred_after_the_promise
    before = signatures("def store: (untyped item) -> void\ndef self.price: () -> Integer")
    after = signatures("@item: String\ndef read: () -> String\ndef self.price: () -> Integer", "def store: (String item) -> void")
    counts = TypingOrigins.report(FILES, before, after)
    assert_equal 5, counts[:total]
    assert_equal 1, counts.dig(:breakdown, :results, :handwritten)
    assert_equal 1, counts.dig(:breakdown, :parameters, :handwritten)
    assert_equal 1, counts.dig(:breakdown, :instance_variables, :generated_newly_typed)
    assert_equal 5, counts[:breakdown].values.sum { _1.values.sum }
    assert_equal 2, counts[:handwritten]
    assert_equal 1, counts[:handwritten_previously_typed]
    assert_equal 2, counts[:generated_newly_typed]
    assert_equal 1, counts[:generated_also_typed_before]
    assert_equal 0, counts[:untyped]
  end

  def test_block_write_lines_are_separate_from_method_variables
    files = { "test/cart_test.rb" => <<~RUBY }
      class CartTest < ActiveSupport::TestCase
        setup { @item = 1; @cost = 2 }
        test("sum") { @item = 3 }
        def reset = @item = 0
      end
    RUBY
    sig = { "sigfactory/cart_test.rbs" => "class CartTest\n@item: Integer\n@cost: Integer\nend" }
    counts = TypingOrigins.report(files, sig, sig)
    assert_equal 2, counts.fetch(:possible_test_block_write_lines)
    assert_equal 1, counts.dig(:breakdown, :instance_variables, :generated_also_typed_before)
    assert_equal 2, counts[:total]
  end

  def test_other_receivers_count_sites_including_nested_definitions
    files = { "test/cart_test.rb" => <<~RUBY }
      class CartTest
        def self.price = 1
        def prepare(cart)
          def cart.price(*args)
            def @item.price(*) = 2
            3
          end
        end
      end
    RUBY
    sig = { "sigfactory/cart_test.rbs" => "class CartTest\nend" }
    counts = TypingOrigins.report(files, sig, sig)
    assert_equal({ definitions: 2, parameter_nodes: 2 }, counts[:defs_on_other_receivers])
    assert_equal 3, counts[:total]
  end

  def test_no_promises
    sig = signatures("def read: () -> String")
    counts = TypingOrigins.report(FILES, sig, sig)
    assert_equal 1, counts[:generated_also_typed_before]
    assert_equal 4, counts[:untyped]
    assert_equal 0, counts[:handwritten]
  end

  def test_a_reopening_and_a_loss
    before = signatures("def read: () -> Integer\n@item: Integer")
    after = signatures("def read: () -> Integer", "def read: () -> Integer")
    counts = TypingOrigins.report(FILES, before, after)
    assert_equal 1, counts[:both]
    assert_equal 1, counts[:lost_types]
    assert_equal 4, counts[:untyped]
  end

  def test_delegation_changes_the_places_at_the_same_total
    files = { "lib/shop.rb" => "class Cart\n delegate :price, to: :item\nend" }
    counts = TypingOrigins.report(files, signatures("def price: (tax: Integer) -> Integer"), signatures("def price: (fee: Integer) -> Integer"))
    assert_equal 1, counts[:removed_places]
    assert_equal 1, counts[:added_places]
    assert_equal 1, counts[:generated_new_place]
    assert_equal 0, counts[:lost_types]
  end

  def test_tests_added_by_the_saved_switch
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig])
        File.write("Steepfile", %Q[target :app do\n  check "app"\n  signature "sig"\nend\n])
        File.write("app/cart.rb", "class Cart; end")
        File.write("test/cart_test.rb", "class CartTest; end")
        project = Sigfactory::Project.open(root)
        settings = Data.define(:inputs, :check_tests, :test_patches)
        facts = settings.new(Data.define(:patterns).new([]), true, [])
        assert_equal [["app/cart.rb"], ["test/cart_test.rb"]], TypingOrigins.groups(project, facts)
        assert_equal [["app/cart.rb"], []], TypingOrigins.groups(project, facts.with(check_tests: false))
      end
    end
  end

  def test_missing_evidence_is_not_zero
    sig = signatures("")
    assert_raises(ArgumentError) { TypingOrigins.report(FILES, signatures("", "@item: Integer"), sig) }
    assert_raises(ArgumentError) { TypingOrigins.report(FILES, sig, {}) }
    assert_raises(ArgumentError) { TypingOrigins.report(FILES, sig, signatures("def price:")) }
    assert_raises(ArgumentError) { TypingOrigins.report({ "a.rb" => "def" }, sig, sig) }
  end
end
