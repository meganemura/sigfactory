# frozen_string_literal: true

require "test_helper"

# The nils that a test writes out for a column of `Model.new`: the rule on
# texts alone, and the check of a booted shop.
class NilGivenTest < Minitest::Test
  def written(text, line: 1, column: 0, columns: %w[code percent])
    row = Sigfactory::Diagnostic.new(path: "test/a.rb", line:, column:, severity: "error", id: "Ruby::UnresolvedOverloading",
                                     message: "Cannot find compatible overloading of method `new` of type `singleton(::Coupon)`",
                                     model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::NilGiven.new(text, [row], ->(model, name) { model == "Coupon" && columns.include?(name) }).written
  end

  def test_which_nils_a_test_means
    assert_equal "Coupon.new(code: raise, percent: raise)", written("Coupon.new(code: nil, percent: nil)")
    assert_equal "Coupon.new(code: raise, name: nil)", written("Coupon.new(code: nil, name: nil)")
    assert_equal "割 = Coupon.new(\n  percent: raise)", written("割 = Coupon.new(\n  percent: nil)", column: 4)
    ["Coupon.new(code: 1)", "Coupon.new(code: [nil])", "Coupon.new(\"code\" => nil)", "Coupon.new(nil)", "Coupon.create!(code: nil)", "coupon.new(code: nil)", "Coupon.new(name: nil)",
     "Coupon.new(code: nil); Coupon.new(code: nil)"].each_with_index { |text, at| at == 7 ? assert(written(text)) : assert_nil(written(text), text) }
    assert_nil written("Coupon.new(code: nil)", column: 3)
  end

  def test_which_writers_take_a_nil
    takes = ->(body) { Sigfactory::NilGiven.takes_nil?("class Coupon\n  def code=(text)\n    #{body}\n  end\nend\n", 2, "code=") }
    ["self[:code] = text", "super", "self[:code] = text.to_s.strip", "super(text&.strip)", "@code = 1", "self[:code] = text\n    self.percent = rate(1)"].each { assert takes.call(_1), _1 }
    ["self[:code] = text.strip", "super(text + 1)", "raise unless text", "clean(text)", "other = text\n    other.strip", "self[text.size] = text", "[text].each { |one| one.strip }",
     "self[:code] = other { text.strip }"].each { refute takes.call(_1), _1 }
    refute Sigfactory::NilGiven.takes_nil?("def code=(text, more = 1) = super\n", 1, "code=")
  end

  # A nil that a test means goes, and each mistake stays.
  def test_the_check_reads_the_shops_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/nil_given_item_test.rb"), <<~RUBY)
        require "test_helper"

        class NilGivenItemTest < ActiveSupport::TestCase
          test "an item with no sku" do
            item = LineItem.new(sku: nil, quantity: 10)
            assert_not item.valid?
          end

          test "a misspelled column" do
            LineItem.new(sku: nil, quantty: 10)
          end

          test "a wrong value beside it" do
            LineItem.new(sku: nil, quantity: "ten")
          end

          test "a misspelled method on it" do
            LineItem.new(sku: nil).vaild?
          end

          test "a row written out" do
            LineItem.create!(sku: nil, quantity: 10)
          end
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "app/services"))
      File.write(File.join(dir, "app/services/blank_item.rb"), "class BlankItem\n  def make = LineItem.new(sku: nil, quantity: 10)\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.filter_map { _1[/\A\S*?(\w+\.rb:\d+):/, 1] if _1.match?(/nil_given_item|blank_item/) }.uniq
      assert_equal %w[blank_item.rb:2 nil_given_item_test.rb:10 nil_given_item_test.rb:14 nil_given_item_test.rb:18 nil_given_item_test.rb:22], found, out + err
    end
  end
end
