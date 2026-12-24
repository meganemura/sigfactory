# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/own_readers"

# A reader that the app writes for its own variable, behind the app's own
# test of it.
class OwnReadersTest < Minitest::Test
  BASE = <<~'RUBY'
    class ApplicationController < ActionController::Base
      before_action :load_customer

      private

      def load_customer
        @current_customer = Customer.find_by(id: session[:customer_id])
      end

      def current_customer = @current_customer

      def current_order
        @current_order ||= Order.find_by(id: session[:order_id])
      end

      def require_customer
        redirect_to "/login" unless current_customer
      end
    end
  RUBY

  ORDERS = <<~'RUBY'
    class OrdersController < ApplicationController
      before_action :require_customer, only: %i[show edit update]

      def index
        render plain: current_customer.name
      end

      def show
        render plain: current_customer.name.upcase
      end

      def edit
        render plain: current_customer.naem
      end

      def update
        return head(:not_found) unless current_order

        render plain: current_order.created_at.to_date.to_s + current_customer.name
      end

      def new
        render plain: current_order.created_at.to_s
      end

      def create
        head :ok if current_customer && current_customer.orders.any?
      end
    end
  RUBY

  def test_a_call_behind_the_apps_own_test
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/controllers/application_controller.rb" => BASE, "app/controllers/orders_controller.rb" => ORDERS }.each { |path, text| Probe.write(dir, path, text) }
      Probe.write(dir, "config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      out = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers")[1]
      found = out.lines.grep(%r{\Aapp/controllers/}).map { |row| ORDERS.lines[row[/:(\d+):/, 1].to_i - 1].strip }
      assert_equal ["render plain: current_customer.name", "render plain: current_customer.naem", "render plain: current_order.created_at.to_s"], found, out
    end
  end

  def edits(text, others = {}) = Sigfactory::OwnReaders.edits({ "a.rb" => text }, others, [["::Cart", "@owner"]]).fetch("a.rb", []).map { |place| [place[0], place[1]] }

  def test_only_the_one_def_of_a_name_counts
    text = "class Cart\n  def owner = @owner\n  def a = owner.name\n  def b = other.owner\nend\nclass Box < Cart\n  def c = [owner, owner(1), { owner: }]\nend\nclass Lid\n  def d = owner\nend\n"
    assert_equal [[3, 10], [7, 11]], edits(text)
    assert_equal [[3, 10], [7, 11]], edits(text.sub("= @owner", "= @owner ||= pick"))
    assert_equal [], edits(text.sub("= @owner", "= @owner || pick"))
    assert_equal [], edits(text.sub("= @owner", "(name = nil) = @owner"))
    assert_equal [], edits(text, { "b.rb" => "module Late\n  def owner = nil\nend\n" })
    assert_equal [], edits(text, { "b.rb" => "class Box\n  attr_reader :size, :owner\nend\n" })
    assert_equal [], edits(text, { "b.rb" => "class Box\n  alias owner size\nend\n" })
    assert_equal [], edits(text, { "b.rb" => "class Box\n  define_method(:owner) { nil }\nend\n" })
    assert_equal [[3, 10], [7, 11]], edits(text, { "b.rb" => "class Box\n  helper_method :owner\nend\n" })
  end
end
