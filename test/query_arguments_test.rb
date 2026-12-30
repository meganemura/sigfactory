# frozen_string_literal: true

require "test_helper"

# The Arrays and the Hashes that a query taking several columns takes: each
# call that Rails runs passes, and each that the database refuses for a name
# it does not hold is still refused, with the wrong name.
class QueryArgumentsTest < Minitest::Test
  RUNS = <<~RUBY
    Order.select([:id, :total]).to_a
    Order.select(%w[id total]).to_a
    Order.select(:id, [:total, "status"]).to_a
    Order.select(:id, status: :state).to_a
    Order.select({ status: "state" }).to_a
    Order.select([:id, { status: :state }]).to_a
    Order.select("status" => "state").to_a
    Order.joins(:customer).select(:id, customers: [:email]).to_a
    Order.joins(:customer).select(:id, customers: { email: :mail }).to_a
    Order.joins(:customer).select("orders.id", customers: %w[email name]).to_a
    Order.new.line_items.select([:id]).to_a
    Order.group([:status]).count
    Order.group(%i[status total]).count
    Order.joins(:customer).group(:status, customers: :email).count
    Order.joins(:customer).pluck(customers: [:email])
    Order.joins(:customer).pluck(:id, customers: :email)
    Order.joins(:customer).pick(customers: [:email])
    Order.pluck([:id, :total])
    Order.pluck(orders: [:id, "total"])
    Order.select(orders: { id: :number }).to_a
    Order.left_joins(:customer).where(id: 1).order(:id).select(customers: [:email]).to_a
    Order.joins(customer: :orders).pluck("orders.id", customers: [:email])
    Order.joins("JOIN customers ON customers.id = orders.customer_id").pluck(customers: [:email])
    Order.joins("LEFT JOIN customers ON (customers.id = orders.customer_id AND 1 = 1)").pluck(customers: [:email])
    Customer.joins(orders: :line_items).group(line_items: :id).count
    Customer.first&.orders&.joins(:customer)&.pluck(customers: [:email])
    Order.order([:id, "total"]).to_a
    Order.order([{ total: :desc }]).to_a
    Order.order({ total: :desc }).to_a
    Order.order([{ orders: { total: :desc } }]).to_a
    Order.joins(:customer).order([:id, { customers: { email: "DESC", name: :asc } }]).to_a
    Order.includes(:customer).order([orders: { total: :desc }, customers: { email: :asc }]).to_a
    Order.includes(:customer).where(id: 1).reorder([{ customers: { email: :asc } }]).to_a
    Order.reorder([Arel.sql("total > ?"), 1]).to_a
  RUBY

  # Each with what the refusal names.
  REFUSED = {
    "Order.select([:totl]).to_a" => "Order has no column totl. Did you mean total?",
    "Order.select(:id, %i[id totl]).to_a" => "Order has no column totl. Did you mean total?",
    "Order.select(totl: :x).to_a" => "Order has no column totl. Did you mean total?",
    "Order.select([:id, { totl: :x }]).to_a" => "Order has no column totl. Did you mean total?",
    "Order.select(custmers: [:email]).to_a" => "Order has no column custmers.",
    "Order.select(:totl, customers: [:email]).to_a" => "Order has no column totl. Did you mean total?",
    "Order.joins(:customer).select(:id, customers: [:emial]).to_a" => "Customer has no column emial. Did you mean email?",
    "Order.joins(:customer).select(customers: { emial: :mail }).to_a" => "Customer has no column emial. Did you mean email?",
    "Order.joins(:customer).select(customers: :email).to_a" => "Cannot find compatible overloading",
    "Order.group([:sttus]).count" => "Order has no column sttus. Did you mean status?",
    "Order.group(status: :x).count" => "Cannot pass a value of type",
    "Order.joins(:customer).group(customers: [:emial]).count" => "Customer has no column emial. Did you mean email?",
    "Order.select(customers: [:email]).to_a" => "Cannot find compatible overloading",
    "Order.pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.pick(customers: [:email])" => "Cannot find compatible overloading",
    "Order.group(customers: :email).count" => "Cannot pass a value of type",
    "Order.includes(:customer).pluck(:id, line_items: :id)" => "Cannot find compatible overloading",
    "Order.joins(:line_items).pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.joins(:customer).unscope(:joins).pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.joins(:customer).pluck(:id, customers: [:email], line_items: :id)" => "Cannot find compatible overloading",
    "Order.order([{ customers: { email: :desc } }]).to_a" => "Cannot pass a value of type",
    "Order.includes(:line_items).order([{ customers: { email: :desc } }]).to_a" => "Cannot pass a value of type",
    "Order.includes(:customer).order([{ customers: { emial: :desc } }]).to_a" => "Customer has no column emial. Did you mean email?",
    "Order.joins(\"/* JOIN customers ON 1 */\").pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.joins('JOIN coupons AS \"JOIN customers ON\" ON 1=1').pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.joins(\"JOIN customers buyers ON buyers.id = orders.customer_id\").pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.joins(\"JOIN coupons ON coupons.id = orders.coupon_id -- JOIN customers ON 1\").pluck(customers: [:email])" => "Cannot find compatible overloading",
    "Order.pluck([:totl])" => "Order has no column totl. Did you mean total?",
    "Order.pluck(status: :x)" => "Cannot find compatible overloading",
    "Order.pluck(custmers: [:email])" => "Order has no column custmers.",
    "Order.joins(:customer).pick(customers: :emial)" => "Customer has no column emial. Did you mean email?",
    "Order.order([:totl]).to_a" => "Order has no column totl. Did you mean total?",
    "Order.order([:id, { totl: :desc }]).to_a" => "Order has no column totl. Did you mean total?"
  }.freeze

  def test_a_query_takes_the_arrays_and_hashes_rails_takes
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      runs = RUNS.lines(chomp: true)
      File.write(File.join(dir, "app/models/probe.rb"), "class Probe\n  def run\n#{[*runs, *REFUSED.keys].map { "    #{_1}\n" }.join}  end\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "app/models/probe.rb")

      found = out.lines.filter_map { |line| [Integer($1), $2] if line =~ /\Aapp\/models\/probe\.rb:(\d+):\d+: \[error\] (.*)/ }.to_h
      assert_empty found.select { |line, _| line < 3 + runs.size }, err
      REFUSED.each_with_index do |(call, words), index|
        said = found[3 + runs.size + index]
        assert said&.start_with?(words), "#{call}: #{said.inspect}"
      end
    end
  end

  # The two lists above are what Rails and the database do.
  def test_rails_runs_the_calls_that_pass_and_the_database_refuses_the_others
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      File.write(File.join(dir, "calls.json"), JSON.generate([RUNS.lines(chomp: true), REFUSED.keys]))
      File.write(File.join(dir, "probe.rb"), <<~RUBY)
        runs, refused = JSON.parse(File.read("calls.json"))
        raised = ->(call) { eval(call) && nil rescue $!.class.name }
        puts "raised:", runs.select(&raised), "ran:", refused.reject { raised.call(_1) == "ActiveRecord::StatementInvalid" }, "end"
      RUBY
      out = Bundler.with_unbundled_env do
        system("bin/rails", "db:schema:load", chdir: dir, out: File::NULL, err: File::NULL)
        IO.popen(["bin/rails", "runner", "probe.rb"], chdir: dir, err: %i[child out], &:read)
      end

      assert_equal "raised:\nran:\nend\n", out
    end
  end
end
