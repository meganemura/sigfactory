# frozen_string_literal: true

require "test_helper"

# What `sigfactory check` says of the reads of an instance variable that can
# be nil, in a booted app whose pages ask for a sign-in: the reads that a test
# or a callback covers go, and the ones that nothing covers stay.
class GuardedReadsTest < Minitest::Test
  APP = {
    "config/routes.rb" => <<~RUBY,
      Rails.application.routes.draw do
        resources(:orders) { get :all, on: :collection }
        resources :filters
        resources :desk
      end
    RUBY
    "app/controllers/concerns/sign_in.rb" => <<~RUBY,
      module SignIn
        extend ActiveSupport::Concern

        included { before_action :authenticate }

        def authenticate
          @viewer = Customer.find_by(invite_token: session[:c].to_s)
        end

        def require_sign_in
          @viewer ? true : redirect_to("/login")
        end

        def require_staff
          require_sign_in
          if @viewer
            redirect_to "/" if @viewer.name != "staff"
          end
        end

        def greet = @viewer.name.upcase
      end
    RUBY
    "app/controllers/application_controller.rb" => <<~RUBY,
      class ApplicationController < ActionController::Base
        include SignIn
      end
    RUBY
    "app/controllers/filters_controller.rb" => <<~RUBY,
      class FiltersController < ApplicationController
        def index
          @orders = Order.where(customer_id: @viewer&.id)
          @title = @viewer.name if @viewer
          respond_to do |format|
            format.html { @viewer.name }
            format.rss { @title = @viewer.name if @viewer }
          end
        end
      end
    RUBY
    "app/controllers/orders_controller.rb" => <<~RUBY,
      class OrdersController < ApplicationController
        before_action :require_sign_in, except: [:edit]

        def all
          @orders = @viewer.orders
        end

        def create
          @draft = Order.new(note: "a")
          if @draft.save
            redirect_to "/", notice: @draft.created_at.to_date.to_s
          else
            @title = @draft.created_at.to_date
            render :new
          end
        end

        def new
          @draft = Order.new
        end

        def show
          @buyer = Customer.find_by(email: params[:id])
          @title = @buyer.name
        end

        def edit
        end
      end
    RUBY
    "app/controllers/desk_controller.rb" => "class DeskController < ApplicationController\n  def index\n  end\nend\n",
    "app/helpers/desk_helper.rb" => <<~RUBY,
      module DeskHelper
        def as_viewer(viewer)
          @viewer = viewer
          yield
          @viewer = nil
        end
      end
    RUBY
    "app/views/desk/index.html.erb" => "<% as_viewer(nil) do %>x<% end %>\n",
    "app/views/orders/new.html.erb" => "<%= form_with(model: @draft) do |form| %><%= form.text_field :note %><% end %>\n<%= @viewer.name %>\n",
    "app/views/orders/edit.html.erb" => "<%= @viewer.name %>\n"
  }.freeze

  REFUSED = [
    "app/controllers/concerns/sign_in.rb:21", "app/controllers/filters_controller.rb:6", "app/controllers/orders_controller.rb:13", "app/controllers/orders_controller.rb:24", "app/views/orders/edit.html.erb:1"
  ].freeze

  def test_only_the_reads_that_nothing_covers_are_refused
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      APP.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      order = File.join(dir, "app/models/order.rb")
      File.write(order, File.read(order).sub(/^class Order.*$/) { "#{_1}\n  scope :late, ->(who) { who ? where(customer_id: who.id) : all }\n" })
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers", "app/views")
      assert_equal REFUSED, out.scan(%r{^(app/(?:controllers|views)/\S+?:\d+):}).flatten.uniq.sort, out + err
    end
  end
end
