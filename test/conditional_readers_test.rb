# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# What a method keeps under a condition may be nil, and code behind a login is
# not refused for that nil alone.
class ConditionalReadersTest < Minitest::Test
  LOGIN = <<~'RUBY'
    class ApplicationController < ActionController::Base
      private

      def current_customer
        @current_customer ||= Customer.find_by(id: session[:customer_id]) if session[:customer_id]
      end

      def newest_customer
        @newest_customer ||= Customer.find_by(name: "Ann")
      end
    end
  RUBY

  ORDERS = <<~'RUBY'
    class OrdersController < ApplicationController
      before_action { redirect_to "/login" unless current_customer }

      def index
        render plain: current_customer.name.upcase
      end

      def show
        customer = current_customer
        render plain: customer.name
      end

      def edit
        render plain: current_customer.naem
      end

      def update
        customer = current_customer
        customer = newest_customer if params[:newest]
        render plain: customer.email
      end

      def destroy
        render plain: newest_customer.name.downcase
      end
    end
  RUBY

  def test_a_call_behind_a_login
    in_shop do |dir|
      said = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers")
      assert_equal ["render plain: current_customer.naem", "render plain: customer.email", "render plain: newest_customer.name.downcase"], lines(said[1]), said.inspect
      assert_includes said[2], "left out 2 calls on a value that a method keeps under a condition alone"
      listed = Shop.sigfactory(dir, "assumed", "app/controllers")
      assert_equal ["render plain: current_customer.name.upcase", "render plain: customer.name"], lines(listed[1]).select { _1.match?(/customer\.name(?:\.upcase)?\z/) && !_1.include?("newest") }, listed.inspect
    end
  end

  # A person who writes the type means the nil.
  def test_a_type_that_a_person_wrote
    in_shop("sig/login.rbs" => "class ApplicationController\n  private def current_customer: () -> ::Customer?\nend\n") do |dir|
      said = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers")
      assert_includes lines(said[1]), "render plain: customer.name", said.inspect
      refute_includes said[2], "left out"
    end
  end

  def test_the_methods
    decide = lambda do |body, method: true, variable: true|
      decision = ->(name) { Struct.new(:owner, :name, :singleton, :type).new("::Shop::Desk", name, false, "::Customer | nil") }
      decisions = Struct.new(:methods, :variables).new(method ? [decision.("owner")] : [], variable ? [decision.("@owner")] : [])
      Sigfactory::ConditionalReaders.of(["module Shop\n  class Desk\n    def owner\n      #{body}\n    end\n  end\nend\n"], decisions).keys
    end
    memo = "@owner ||= pick if open?"
    [memo, "return unless open?; @owner ||= pick", "if a then @owner ||= pick else @owner = other end"].each { assert_equal ["::Shop::Desk#owner"], decide.(_1), _1 }
    ["@owner ||= pick", "@owner if open?", "log; @owner ||= pick"].each { assert_empty decide.(_1), _1 }
    assert_empty decide.(memo, method: false)
    assert_empty decide.(memo, variable: false)
  end

  private

  def in_shop(more = {})
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/controllers/application_controller.rb" => LOGIN, "app/controllers/orders_controller.rb" => ORDERS, "config/sigfactory.rb" => "Sigfactory.infer_types = true\n", **more }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      yield dir
    end
  end

  def lines(out) = out.lines.grep(%r{\Aapp/controllers/orders}).map { |row| ORDERS.lines[row[/:(\d+):/, 1].to_i - 1].strip }
end
