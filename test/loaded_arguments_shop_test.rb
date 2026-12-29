# frozen_string_literal: true

require "test_helper"

# A record that a query loaded, handed to a def of the app's own, in a booted
# shop where some text builds line items: the check reads its columns without
# the nil of a record with no row, and keeps the nil where a caller may hand
# one. Each line that has to stay reported says so.
class LoadedArgumentsShopTest < Minitest::Test
  FILES = {
    "app/models/bill.rb" => <<~RUBY,
      class Bill
        def rows(id) = Order.find(id).line_items.map { |line| row(line) }
        def named(id) = Order.find(id).line_items.each { |line| year(line: line) }
        def rated = LineItem.where(quantity: 1).sum { |line| worth(line, by: 2) }

        def gift(id)
          order = Order.find(id)
          order.line_items.build(sku: "GIFT")
          order.save!
        end

        def drafts(id)
          draft(Order.first!.line_items.build)
          mixed(LineItem.find(1))
          mixed(LineItem.new)
          sought(LineItem.find_or_initialize_by(sku: "a"))
          outer(LineItem.new)
          written(LineItem.find(1), id)
          one(LineItem.find(1)); one(LineItem.new)
          picked(id ? LineItem.find(1) : LineItem.new)
          by_symbol(LineItem.find(1))
          [LineItem.new].each { |line| looped(line) }
          again(LineItem.find(1))
          RestockJob.new.perform(LineItem.find(1))
          RestockJob.perform_now(LineItem.new)
        end

        private

        def row(line) = { price: line.unit_price.cents, day: line.created_at.iso8601, total: worth(line) }
        def worth(line, by: 1) = line.unit_price.cents * by
        def year(line:) = line.created_at.year
        def draft(line) = line.unit_price.cents # told
        def mixed(line) = line.unit_price.cents # told
        def sought(line) = line.unit_price.cents # told
        def outer(line) = inner(line)
        def inner(line) = line.unit_price.cents # told
        def one(line) = line.unit_price.cents # told
        def picked(line) = line.unit_price.cents # told
        def looped(line) = line.unit_price.cents # told

        def again(line)
          shown(line.dup)
          labelled(line: line.order.line_items.new)
        end

        def shown(line) = line.created_at.year # told
        def labelled(line:) = line.unit_price.cents # told

        def written(line, again)
          line = LineItem.new if again
          line.unit_price.cents # told
        end

        def by_symbol(line)
          line.unit_price.centz # told
          line.unit_price.cents
        end
      end
    RUBY
    "app/controllers/bills_controller.rb" => <<~RUBY,
      class BillsController < ActionController::Base
        before_action :require_customer

        def show
          order = current_customer.orders.find(params[:id])
          render json: order.line_items.map { |line| line_json(line) }
        end

        private

        def require_customer
          head :forbidden unless current_customer
        end

        def current_customer
          @current_customer ||= Customer.find_by(id: session[:customer_id])
        end

        def line_json(line) = { price: line.unit_price.cents }
      end
    RUBY
    "app/models/stamp.rb" => <<~RUBY,
      class Stamp
        def first = stamp_line(LineItem.find(1))
        def stamp_line(line) = line.unit_price.cents # told
      end
    RUBY
    "app/models/seal.rb" => <<~RUBY,
      class Seal
        class << self
          def seal_line(line) = new.seal_line(line)
          def seal_day(line) = line.created_at.year # told
        end

        def seal_line(line) = line.unit_price.cents # told

        def self.run(seals)
          seal_line(LineItem.new)
          seal_day(LineItem.new)
        end
      end
    RUBY
    "lib/tasks/stamps.rake" => <<~RUBY,
      task(stamp: :environment) { Stamp.new.stamp_line(LineItem.new) }
    RUBY
    "app/jobs/restock_job.rb" => <<~RUBY,
      class RestockJob < ActiveJob::Base
        def perform(line) = line.unit_price.cents # told
      end
    RUBY
    "app/helpers/bills_helper.rb" => <<~RUBY,
      module BillsHelper
        def bill_line(line) = line.unit_price.cents
        def bill_draft(line) = line.unit_price.cents # told
      end
    RUBY
    "app/views/bills/index.html.erb" => <<~ERB
      <% Order.find(1).line_items.each do |line| %><%= bill_line(line) %><%= bill_draft(line) %><% end %>
      <%= bill_draft(LineItem.new) %>
    ERB
  }.freeze

  def test_only_what_a_new_record_may_reach
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")

      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_path_exists File.join(dir, "sig/sigfactory/bill.rbs"), out + err
      assert_includes File.read(File.join(dir, "sig/sigfactory/bill.rbs")), "def row: (::LineItem & ::LineItem::_Unsaved line)"
      wanted = FILES.flat_map { |path, text| text.lines.each.with_index(1).filter_map { |line, at| "#{path}:#{at}" if line.include?("# told") } }
      told = out.lines.filter_map { _1[/\A(#{Regexp.union(FILES.keys)}:\d+):/, 1] }.uniq
      assert_equal wanted.sort, told.sort, out
      refute_match(/_sigfactory_/, out)
    end
  end
end
