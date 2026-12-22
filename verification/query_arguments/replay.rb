# frozen_string_literal: true

# From the candidate checkout: bundle exec ruby -Itest PATH
# Set SIGFACTORY_CHECKER to scarp or steep. Force lazy queries to hit SQLite.
require "test_helper"
require "open3"
require "json"

class QueryArgumentsReplay < Minitest::Test
  def test_sql_identifier
    calls = {}
    { %q{JOIN coupons AS "JOIN customers ON" ON 1=1} => true,
      %q{JOIN customers ON (customers.id = orders.customer_id)} => false,
      %q{JOIN customers ON customers.id = orders.customer_id /* customer */} => false,
      %q{JOIN "customers" ON customers.id = orders.customer_id} => false }.each do |join, fails|
      %w[pluck pick].each do |op|
        calls["Order.joins(#{join.inspect}).#{op}(customers: [:email])"] = fails
      end
    end
    check_queries(calls)
  end

  def test_sql_join
    calls = {}
    [
      "JOIN customers ON customers.id = orders.customer_id",
      "JOIN coupons ON coupons.id = orders.coupon_id /* JOIN customers ON customers.id = orders.customer_id */",
      "JOIN coupons ON coupons.id = orders.coupon_id"
    ].each_with_index do |join, i|
      %w[pluck pick].each do |op|
        calls["Order.joins(#{join.inspect}).#{op}(customers: [:email])"] = i != 0
      end
    end
    check_queries(calls)
  end

  def test_table_and_receiver
    calls = {}
    { select: ".to_a", pluck: "", pick: "", group: ".count" }.each do |op, suffix|
      read = op == :group ? ":email" : "[:email]"
      ["Order", "Order.joins(:customer)"].each do |receiver|
        calls["#{receiver}.#{op}(customers: #{read})#{suffix}"] = receiver == "Order"
      end
      %w[Coupon GiftCoupon].product(%w[code other_code bad_code]).each do |receiver, column|
        calls["#{receiver}.#{op}(coupons: [:#{column}])#{suffix}"] =
          column == "bad_code" || (receiver == "Coupon" && column == "other_code")
      end
    end

    check_queries(calls)
  end

  def test_joined_subclass_alias
    joined(false)
  end

  def test_joined_parent_alias
    joined(true)
  end

  def joined(parent_alias)
    calls = {}
    { select: ".to_a", pluck: "", pick: "", group: ".count" }.each do |op, suffix|
      %w[code other_code bad_code].each do |column|
        calls["Order.joins(:coupon).#{op}(coupons: [:#{column}])#{suffix}"] =
          column == "bad_code" || (column == "other_code" && !parent_alias)
      end
    end
    check_queries(calls, parent_alias:)
  end

  def check_queries(calls, parent_alias: false)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "app/models/gift_coupon.rb", <<~SRC)
        class GiftCoupon < Coupon
          alias_attribute :other_code, :code
        end
      SRC
      if parent_alias
        File.open(File.join(root, "app/models/coupon.rb"), "a") do |file|
          file.puts "\nclass Coupon; alias_attribute :other_code, :code; end"
        end
      end
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/probe.rb"
      methods = calls.keys.each_with_index.map { |expr, i| "  def run#{i} = #{expr}" }
      Probe.write(root, path, "class Probe\n#{methods.join("\n")}\nend\n")
      script = <<~SRC
        require "./config/environment"
        puts JSON.generate(#{calls.size}.times.map do |i|
          Probe.new.public_send("run" + i.to_s)
          false
        rescue ActiveRecord::StatementInvalid
          true
        end)
      SRC
      out, err, status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert status.success?, err
      assert_equal calls.values, JSON.parse(out.lines.last)
      code, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      assert_includes [0, 1], code, log
      errors = report.lines.filter_map { |line| Integer($1) if line =~ /\Aapp\/models\/probe\.rb:(\d+):\d+: \[error\]/ }
      missed, extra = [], []
      calls.each_with_index do |(call, fails), i|
        flagged = errors.include?(i + 2)
        missed << call if fails && !flagged
        extra << call if !fails && flagged
      end
      assert_equal({ missed: [], extra: [] }, { missed: missed, extra: extra })
    end
  end
end
