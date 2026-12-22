# Ordinary query calls of the shop that Rails takes. Copied to app/services of
# a booted copy of test/fixture/shop:
#
#   bin/rails runner 'QueryArgs.run'              # each works
#   sigfactory check --no-baseline                # each line below that is named is a false finding
#
# On main 79abfdba with Rails 8.1, Steep and scarp refuse nine: an array to
# select and group, and a hash to select, reselect, and pluck.
class QueryArgs
  CALLS = {
    select_array: -> { Order.select([:id, :total]).to_a },
    select_strings: -> { Order.select(%w[id total]).to_a },
    select_alias: -> { Order.select(:id, status: :state).to_a },
    select_table: -> { Order.joins(:customer).select(:id, customers: [:email]).to_a },
    select_table_alias: -> { Order.joins(:customer).select(:id, customers: { email: :mail }).to_a },
    reselect_alias: -> { Order.select(:id).reselect(:id, status: :state).to_a },
    group_array: -> { Order.group([:status]).count },
    group_two: -> { Order.group(%i[status total]).count },
    order_array: -> { Order.order([:id]).to_a },
    order_table: -> { Order.joins(:customer).order(customers: { name: :asc }).to_a },
    pluck_table: -> { Order.joins(:customer).pluck(customers: [:email]) },
    pluck_table_string: -> { Order.joins(:customer).pluck("customers.email") },
    where_table: -> { Order.joins(:customer).where(customers: { name: "a" }).to_a },
    in_order_of: -> { Order.in_order_of(:status, %w[paid pending]).to_a },
    with_cte: -> { Order.with(big: Order.where("total > 1")).to_a },
    distinct_count: -> { Order.distinct.count(:status) },
    select_block: -> { Order.select { |o| o.paid? } },
  }

  def self.run
    CALLS.each do |name, call|
      call.call
      puts "#{name} works"
    rescue StandardError => e
      puts "#{name} fails #{e.class}"
    end
  end
end
