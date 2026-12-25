# frozen_string_literal: true

require "test_helper"

# The check of a page whose variable may be nil, in the booted shop: it says
# nothing where every render of the page has tested the variable, and refuses
# the call where one has not.
class ViewHoldsShopTest < Minitest::Test
  CONTROLLER = <<~RUBY
    class LooksController < ActionController::Base
      before_action :find_customer

      def create
        if @customer
          render :found
        else
          render :missing, status: :not_found
        end
      end

      def update
        @title = "for \#{@customer.email}"
        render :shown
      end

      private

      def find_customer
        @customer = Customer.find_by(email: params[:email])
      end
    end
  RUBY

  def test_the_check_refuses_a_nil_only_where_a_render_finds_one
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\nSigfactory.check_templates = true\n", mode: "a")
      Probe.write(root, "app/controllers/looks_controller.rb", CONTROLLER)
      %w[found missing shown].each { Probe.write(root, "app/views/looks/#{_1}.html.erb", "<p>\n<% 2.times do %><%= @customer.email %><% end %></p>\n") }
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      said = Shop.sigfactory(root, "check", "--no-baseline").first(2).join.lines.grep(/looks/)

      assert_equal ["app/controllers/looks_controller.rb:13", "app/views/looks/missing.html.erb:2"], said.map { _1[/\A[^:]+:\d+/] }.uniq, said.join
      assert_includes File.read(File.join(root, "sig/sigfactory/_views.rbs")), "@customer: ::Customer | nil"
    end
  end
end
