# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# What a method keeps under a condition may be nil, and code behind a login is
# not refused for that nil alone.
class ConditionalMemoCheckTest < Minitest::Test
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

      def new
        @customer = current_customer
        @customer.name.upcase
        Greeting.new(current_customer).text
        word = current_customer ? nil : "a"
        render plain: word.upcase
      end

      def destroy
        render plain: newest_customer.name.downcase
      end

      def create
        render plain: hello + Enquiry.new("Zed").customer.name
      end

      def search
        render plain: Gateway.client.charge(5) + Gateway.client.chrage(5)
        render plain: current_customer.name if current_customer
      end

      private

      def hello(customer = current_customer) = "Dear #{customer.name}"
    end
  RUBY

  # What a class keeps itself is read so too.
  GATEWAY = <<~'RUBY'
    class Gateway
      def self.client
        @client ||= new(ENV["GATEWAY_KEY"].to_s) if ENV["GATEWAY_KEY"]
      end

      def initialize(key)
        @key = key
      end

      def charge(cents) = "charged #{cents} with #{@key.size}"
    end
  RUBY

  # It shares the name of a variable with the controller, and its nil is its own.
  ENQUIRY = <<~'RUBY'
    class Enquiry
      attr_reader :customer

      def initialize(name)
        @customer = Customer.find_by(name: name)
      end
    end
  RUBY

  GREETING = <<~'RUBY'
    class Greeting
      def initialize(customer)
        @customer = customer
      end

      def text = @customer.name
    end
  RUBY

  def test_a_call_behind_a_login
    in_shop do |dir|
      said = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers")
      assert_equal ["render plain: current_customer.naem", "render plain: customer.email", "render plain: word.upcase", "render plain: newest_customer.name.downcase", %q(render plain: hello + Enquiry.new("Zed").customer.name), "render plain: Gateway.client.charge(5) + Gateway.client.chrage(5)"], lines(said[1]), said.inspect
      refute_match(/greeting\.rb/, said[1])
      assert_includes said[2], "left out 5 calls on a value that a method keeps under a condition alone"
      assert_includes File.read(File.join(dir, "sig/sigfactory/application_controller.rbs")), "def current_customer: () ?{ (?) -> untyped } -> (::Customer | nil)"
      listed = Shop.sigfactory(dir, "assumed", "app/controllers", "app/services/greeting.rb")
      assert_equal ["render plain: current_customer.name.upcase", "render plain: customer.name", "@customer.name.upcase"], lines(listed[1]).select { _1.match?(/customer\.name(?:\.upcase)?\z|if current_customer/) && !_1.match?(/newest|Enquiry/) }, listed.inspect
      assert_match(%r{^app/services/greeting\.rb:6:}, listed[1])
    end
  end

  # A person who writes the type means the nil. The one left is of another class.
  def test_a_type_that_a_person_wrote
    in_shop("sig/login.rbs" => "class ApplicationController\n  private def current_customer: () -> ::Customer?\nend\n") do |dir|
      said = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers")
      assert_includes lines(said[1]), "render plain: customer.name", said.inspect
      assert_includes said[2], "left out 1 call on"
    end
  end

  private

  def in_shop(more = {})
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/controllers/application_controller.rb" => LOGIN, "app/controllers/orders_controller.rb" => ORDERS, "app/services/greeting.rb" => GREETING, "app/services/enquiry.rb" => ENQUIRY, "app/services/gateway.rb" => GATEWAY, "config/sigfactory.rb" => "Sigfactory.infer_types = true\n", **more }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      yield dir
    end
  end

  def lines(out) = out.lines.grep(%r{\Aapp/controllers/orders}).map { |row| ORDERS.lines[row[/:(\d+):/, 1].to_i - 1].strip }
end
