# frozen_string_literal: true

require "test_helper"

# sigfactory check in a booted shop, on tests that hold only where a reader
# is not nil without naming it alone (ReaderTests): a method of the model
# whose body says so, or a safe navigation from the reader.
class ReaderTestsShopTest < Minitest::Test
  # Each def is kept or refused as its name says.
  ORDER = <<~'RUBY'
  def placed? = placed_at.present?

  def dropped? = coupon.present? && forget

  def forget = (self.coupon = nil; true)

  def recent
    placed? && placed_at.future?
  end

  def label
    return unless coupon&.percent
    coupon.code
  end

  def told
    if coupon&.percent && note
      <<~TEXT
        #{coupon.code}
      TEXT
    end
  end

  def changed
    return unless coupon&.percent
    self.coupon = nil
    coupon.code
  end

  def written_by_the_test
    return unless dropped?
    coupon.code
  end

  def ensured
    return unless coupon&.percent
  ensure
    coupon.code
  end

  def branched
    return unless coupon&.percent if note
    coupon.code
  end

  def later
    return unless coupon&.percent
    proc { coupon.code }
  end

  def denied
    return if coupon&.percent
    coupon.code
  end

  def answered_by_nil
    return unless coupon&.percent.nil?
    coupon.code
  end

  def a_local(placed_at)
    return unless placed?
    self.placed_at.future?
  end
  RUBY

  def test_which_tests_keep_a_read
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/models/order.rb")
      text = File.read(path)
      File.write(path, text.sub(/^end\n\z/) { "\n#{ORDER.gsub(/^(?=.)/, "  ")}end\n" })
      _, out, err = Shop.sigfactory(dir, "check", "app/models/order.rb")
      lines = File.read(path).lines
      refused = out.lines.grep(/nil/).map { |line| lines[0, line[/:(\d+):/, 1].to_i].reverse.find { _1.start_with?("  def ") }[/def ([a-z_?]+)/, 1] }
      assert_equal %w[changed written_by_the_test ensured branched later denied answered_by_nil a_local], refused, out + err
    end
  end
end
