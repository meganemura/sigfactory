require "fileutils"
D = ARGV[0]
def w(p, t) = (FileUtils.mkdir_p(File.dirname("#{D}/#{p}")); File.write("#{D}/#{p}", t))
w "app/controllers/concerns/k_authentication.rb", <<~'R'
  module KAuthentication
    extend ActiveSupport::Concern

    included do
      before_action :require_authentication
      helper_method :authenticated?, :signed_in_customer
    end

    class_methods do
      def allow_unauthenticated_access(**options)
        skip_before_action :require_authentication, **options
      end
    end

    private
      def authenticated?
        resume_session
      end

      def require_authentication
        resume_session || request_authentication
      end

      def resume_session
        KCurrent2.customer ||= find_session_by_cookie
      end

      def signed_in_customer
        KCurrent2.customer
      end

      def find_session_by_cookie
        Customer.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
      end

      def request_authentication
        session[:return_to_after_authenticating] = request.url
        redirect_to "/session/new"
      end

      def after_authentication_url
        session.delete(:return_to_after_authenticating) || root_url
      end

      def root_url
        "/"
      end

      def start_new_session_for(customer)
        customer.orders.create!(note: request.user_agent, total: 1).tap do |order|
          KCurrent2.customer = customer
          cookies.signed.permanent[:session_id] = { value: order.id, httponly: true, same_site: :lax }
        end
      end

      def terminate_session
        KCurrent2.customer&.touch
        cookies.delete(:session_id)
      end
  end
R
w "app/models/k_current2.rb", <<~'R'
  class KCurrent2 < ActiveSupport::CurrentAttributes
    attribute :customer
    delegate :name, to: :customer, allow_nil: true
  end
R
w "app/controllers/k_sessions_controller.rb", <<~'R'
  class KSessionsController < ActionController::Base
    include KAuthentication
    allow_unauthenticated_access only: %i[ new create ]
    rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to "/session/new", alert: "Try again later." }

    def new
    end

    def create
      if customer = Customer.find_by(name: params[:name])
        start_new_session_for customer
        redirect_to after_authentication_url
      else
        redirect_to "/session/new", alert: "Try another email address or password."
      end
    end

    def destroy
      terminate_session
      redirect_to "/session/new"
    end
  end
R
w "app/controllers/k_api_controller.rb", <<~'R'
  class KApiController < ActionController::API
    include ActionController::HttpAuthentication::Token::ControllerMethods
    include ActionController::MimeResponds
    before_action :authenticate
    before_action :load_customer, except: %i[index]
    before_action :load_order, only: %i[show update]
    rescue_from ActiveRecord::RecordNotFound do |error|
      render json: { error: error.message }, status: :not_found
    end
    rescue_from ActiveRecord::RecordInvalid, with: :invalid
    rescue_from ActionController::ParameterMissing do
      head :bad_request
    end

    def index
      customers = Customer.where("name LIKE ?", "%#{Customer.sanitize_sql_like(params[:q].to_s)}%")
      customers = customers.order(sort_column => sort_direction)
      expires_in 5.minutes, public: true
      render json: {
        data: customers.limit(per_page).map { |customer| serialize(customer) },
        meta: { total: customers.count, page: page, next: (page + 1 if customers.size > per_page) }.compact
      }
    end

    def show
      return unless stale?(@order)

      render json: serialize_order(@order).merge(customer: serialize(@customer))
    end

    def create
      order = @customer.orders.new(order_params)
      order.total ||= 0
      order.save!
      render json: serialize_order(order), status: :created, location: "/orders/#{order.id}"
    end

    def update
      @order.assign_attributes(order_params)
      if @order.changed? && @order.save
        render json: serialize_order(@order)
      else
        render json: { errors: @order.errors.to_hash(true) }, status: :unprocessable_entity
      end
    end

    def bulk
      results = params.fetch(:orders, []).map.with_index do |attrs, index|
        order = @customer.orders.build(attrs.permit(:note, :total))
        [index, order.save ? :ok : order.errors.full_messages]
      end
      render json: results.to_h
    end

    private

    def authenticate
      authenticate_or_request_with_http_token do |token, _options|
        ActiveSupport::SecurityUtils.secure_compare(token, ENV.fetch("API_TOKEN", "x"))
      end
    end

    def load_customer = @customer = Customer.find(params[:customer_id])

    def load_order
      @order = @customer.orders.find(params[:id])
    end

    def order_params
      params.expect(order: [:note, :total, { tags: [] }])
    end

    def serialize(customer) = customer.as_json(only: [:id, :name]).merge("orders" => customer.orders.size)

    def serialize_order(order)
      { id: order.id, note: order.note, total: order.total, at: order.created_at.iso8601, placed: order.placed_at&.to_date }
    end

    def sort_column = Customer.column_names.include?(params[:sort]) ? params[:sort] : "name"

    def sort_direction = %w[asc desc].include?(params[:dir]) ? params[:dir] : "asc"

    def page = [params.fetch(:page, 1).to_i, 1].max

    def per_page
      params[:per].to_i.clamp(1, 100)
    end

    def invalid(exception)
      render json: { errors: exception.record.errors.full_messages }, status: :unprocessable_entity
    end
  end
R
w "app/channels/k_channel.rb", <<~'R'
  class KChannel < ApplicationCable::Channel
    before_subscribe { reject unless params[:room] }
    after_unsubscribe -> { stop_all_streams }
    periodically :ping, every: 5.seconds
    periodically(every: 1.minute) { ping }
    rescue_from(StandardError) { |e| transmit({ error: e.message }) }

    def subscribed
      @order = Order.find(params[:id])
      stream_for @order, coder: ActiveSupport::JSON do |message|
        transmit message
      end
      stream_from "all"
    end

    def speak(data)
      @order.update!(note: data["text"])
      self.class.broadcast_to(@order, text: data.fetch("text"), at: Time.current.to_i)
      ActionCable.server.broadcast("all", { id: @order.id })
    end

    private

    def ping = transmit({ ping: Time.now.to_f })
  end
R
w "app/helpers/k_page_helper.rb", <<~'R'
  module KPageHelper
    STATUS = { "open" => "green", "done" => "gray" }.freeze

    def status_badge(order)
      color = STATUS.fetch(order.status.to_s) { "red" }
      tag.span order.status.to_s.humanize, class: ["badge", "badge-#{color}", { "is-new": order.created_at > 1.day.ago }]
    end

    def nav_item(name, path, **options, &block)
      active = current_page?(path)
      options[:class] = [options[:class], ("active" if active)].compact.join(" ")
      content_tag(:li, **options) do
        block ? link_to(path, &block) : link_to(name, path)
      end
    end

    def page_title(title = nil)
      if title
        content_for :title, title
      else
        [content_for(:title), "Shop"].compact.join(" | ")
      end
    end

    def sorted(column, label = column.to_s.titleize)
      direction = params[:sort] == column.to_s && params[:dir] != "desc" ? "desc" : "asc"
      link_to label, request.query_parameters.merge(sort: column, dir: direction), rel: "nofollow"
    end

    def flash_messages
      safe_join(flash.map { |type, message| tag.div(message, class: "flash flash-#{type}", role: "alert") })
    end

    def money(cents, currency: "JPY")
      return "-" if cents.nil?

      number_to_currency(cents / 100.0, unit: currency == "JPY" ? "¥" : currency, precision: 0)
    end

    def avatar(customer, size: 40)
      initials = customer.name.to_s.split.map(&:first).first(2).join.upcase
      image_tag("https://example.com/#{Digest::MD5.hexdigest(customer.name.to_s.downcase)}?s=#{size}", alt: initials, width: size, height: size)
    end

    def field_error(form, name)
      return unless form.object&.errors&.include?(name)

      tag.p(form.object.errors[name].to_sentence, class: "error")
    end
  end
R
w "app/controllers/k_pages_controller.rb", <<~'R'
  class KPagesController < ActionController::Base
    include KAuthentication
    helper KPageHelper, MoneyHelper
    helper :k_page
    before_action :set_order, only: %i[show edit]

    def index
      @orders = Order.includes(:customer).order(created_at: :desc).limit(20)
      @by_day = @orders.group_by { |order| order.created_at.to_date }
      @stats = { count: Order.count, total: Order.sum(:total), average: Order.average(:total)&.round(1) }
      @customers = Customer.pluck(:name, :id)
    end

    def show
      @comments = Comment.limit(3)
      @title = "Order #{@order.id}"
    end

    def edit
    end

    def new
      @order = Order.new
    end

    private

    def set_order
      @order = Order.find(params[:id])
    end
  end
R
w "app/views/k_pages/index.html.erb", <<~'R'
  <% page_title "Orders" %>
  <%= flash_messages %>
  <p><%= pluralize(@stats[:count], "order") %>, <%= money(@stats[:total]) %>, <%= @stats[:average] || "none" %></p>
  <% if authenticated? && signed_in_customer %>
    <%= link_to signed_in_customer.name, "/me" %>
  <% end %>
  <% @by_day.each do |day, orders| %>
    <h2><%= l day, format: :long %> (<%= orders.size %>)</h2>
    <ul>
      <% orders.each_with_index do |order, i| %>
        <li id="<%= dom_id(order) %>" class="<%= cycle("odd", "even") %>">
          <%= i + 1 %>. <%= link_to order.note.presence || "Untitled", order_path(order) %>
          <%= order.customer.name %>
          <%= status_badge(order) %>
          <%= time_tag order.created_at %>
          <%= order.placed_at ? time_ago_in_words(order.placed_at) : "not yet" %>
          <%= render "k_pages/row", order: order, index: i %>
        </li>
      <% end %>
    </ul>
  <% end %>
  <% if @orders.empty? %><p>None</p><% end %>
  <%= render partial: "k_pages/row", collection: @orders, as: :order, locals: { index: 0 } %>
  <%= form_with url: "/search", method: :get do |f| %>
    <%= f.search_field :q, value: params[:q], placeholder: "Search" %>
    <%= f.select :customer, options_for_select(@customers, params[:customer]), include_blank: true %>
    <%= f.button "Go", type: :submit do %><b>Go</b><% end %>
  <% end %>
  <% content_for :sidebar do %>
    <%= nav_item "Home", "/" %>
    <%= nav_item(nil, "/x", class: "a") { tag.b("X") } %>
  <% end %>
  <%= yield :sidebar %>
  <%= sorted :created_at %>
  <% cache @orders do %><%= @orders.map(&:id).join(", ") %><% end %>
R
w "app/views/k_pages/_row.html.erb", <<~'R'
  <div data-id="<%= order.id %>" data-index="<%= index %>"><%= truncate(order.note.to_s, length: 20) %>
  <% if local_assigns[:footer] %><%= footer %><% end %>
  <% if defined?(extra) %><%= extra %><% end %></div>
R
w "app/views/k_pages/show.html.erb", <<~'R'
  <h1><%= @title %></h1>
  <%= avatar(@order.customer, size: 20) %>
  <dl>
    <% { "Note" => @order.note, "Total" => money(@order.total), "Placed" => @order.placed_at&.to_fs(:short) }.each do |label, value| %>
      <% next if value.blank? %>
      <dt><%= label %></dt><dd><%= value %></dd>
    <% end %>
  </dl>
  <% if @order.placed_at? %><%= @order.placed_at.strftime("%F") %><% end %>
  <% if (coupon = @order.coupon) %><%= coupon.id %><% end %>
  <% @comments.each do |comment| %><%= simple_format comment.id.to_s %><% end %>
  <% unless @comments.any? %>none<% end %>
  <%= button_to "Delete", order_path(@order), method: :delete, data: { turbo_confirm: "Sure?" } %>
  <%= tag.time @order.created_at.to_fs, datetime: @order.created_at.iso8601 %>
  <%= raw @order.to_json %>
  <script><%= javascript_tag "x = #{@order.id.to_json}" %></script>
R
w "app/views/k_pages/_form.html.erb", <<~'R'
  <%= form_with model: order, url: "/orders", class: "form", data: { controller: "x" } do |form| %>
    <% if order.errors.any? %>
      <h2><%= pluralize(order.errors.count, "error") %></h2>
      <% order.errors.each do |error| %><li><%= error.full_message %></li><% end %>
    <% end %>
    <%= form.label :note, style: "display: block" %>
    <%= form.text_area :note, rows: 3, required: true, class: { "is-invalid" => order.errors[:note].any? } %>
    <%= field_error form, :note %>
    <%= form.collection_select :customer_id, Customer.order(:name), :id, :name, prompt: true %>
    <%= form.number_field :total, min: 0, step: 1 %>
    <%= form.fields_for :line_items do |item| %><%= item.number_field :quantity %><% end %>
    <%= form.datetime_field :placed_at %>
    <%= form.submit order.new_record? ? "Create" : "Update" %>
  <% end %>
R
w "app/views/k_pages/new.html.erb", "<%= render \"form\", order: @order %>\n<%= link_to \"Back\", :back %>\n"
w "app/views/k_pages/edit.html.erb", "<%= render \"form\", order: @order %>\n<% @page_class = \"edit\" %>\n<%= @page_class %>\n"
w "app/views/layouts/k_pages.html.erb", <<~'R'
  <!DOCTYPE html>
  <html lang="<%= I18n.locale %>">
    <head>
      <title><%= content_for(:title) || "Shop" %></title>
      <%= csrf_meta_tags %>
      <%= csp_meta_tag %>
      <%= yield :head %>
      <%= stylesheet_link_tag "application", "data-turbo-track": "reload" %>
    </head>
    <body class="<%= class_names(controller_name, action_name, admin: signed_in_customer&.id == 1) %>">
      <% flash.each do |type, message| %><div class="<%= type %>"><%= message %></div><% end %>
      <% if notice.present? %><p><%= notice %></p><% end %>
      <main><%= yield %></main>
      <%= content_for?(:footer) ? yield(:footer) : "© #{Date.current.year}" %>
      <%= Rails.env.production? ? "" : Rails.application.class.module_parent_name %>
    </body>
  </html>
R
w "test/controllers/k_pages_controller_test.rb", <<~'R'
  require "test_helper"

  class KPagesControllerTest < ActionDispatch::IntegrationTest
    include ActiveJob::TestHelper
    setup do
      @customer = Customer.create!(name: "A")
      @order = @customer.orders.create!(note: "x", total: 3)
    end
    teardown { travel_back }

    test "index" do
      get "/k_pages", params: { q: "x" }, headers: { "X-A" => "1" }
      assert_response :success
      assert_select "li", count: 1 do |items|
        assert_equal 1, items.size
      end
      assert_match(/x/, response.body)
      assert_equal "x", JSON.parse(@response.body)["note"] if false
    end

    test "create" do
      assert_difference -> { Order.count } => 1, "Customer.count" => 0 do
        post "/orders", params: { order: { note: "a" } }, as: :json
      end
      assert_redirected_to order_url(Order.last)
      follow_redirect!
      assert_equal "ok", flash[:notice]
      assert_enqueued_with(job: ActiveJob::Base) { @order.touch }
      assert_raises(ActiveRecord::RecordInvalid) { Order.create! }.then { |e| assert_includes e.message, "x" }
      travel_to Time.zone.local(2024, 1, 1) do
        assert_equal 2024, Time.current.year
      end
      freeze_time
      sign_in_as @customer
      assert_not @order.reload.note.nil?
      assert_nil @order.placed_at
      assert_changes -> { @order.reload.note }, from: "x", to: "y" do
        @order.update!(note: "y")
      end
    end

    private

    def sign_in_as(customer, **opts)
      cookies[:session_id] = customer.id
      post "/session", params: { name: customer.name, **opts }
    end
  end
R
w "lib/tasks/k.rake", <<~'R'
  namespace :k do
    desc "Clean"
    task :clean, [:days] => :environment do |_task, args|
      days = (args[:days] || 30).to_i
      count = Order.where(created_at: ..days.days.ago).delete_all
      puts "Deleted #{count}"
      Rake::Task["k:report"].invoke(count)
    end

    task report: :environment do
      Order.find_each.with_index { |order, i| puts "#{i}: #{order.note}" if (i % 100).zero? }
      abort "none" if Order.none?
    end
  end
R
w "app/services/k_import.rb", <<~'R'
  class KImport
    Result = Struct.new(:created, :failed, keyword_init: true) do
      def success? = failed.empty?
      def total
        created.size + failed.size
      end
    end

    attr_reader :rows, :logger

    def self.call(...) = new(...).call

    def initialize(rows, logger: Rails.logger, dry_run: false)
      @rows = rows
      @logger = logger
      @dry_run = dry_run
      @cache = {}
      @result = Result.new(created: [], failed: [])
    end

    def call
      ApplicationRecord.transaction do
        rows.each.with_index(1) do |row, line|
          import(row, line)
        rescue ActiveRecord::RecordInvalid => e
          @result.failed << [line, e.record.errors.full_messages]
          logger.warn("line #{line}: #{e.message}")
        end
        raise ActiveRecord::Rollback if dry_run?
      end
      @result
    end

    private

    def dry_run? = @dry_run

    def import(row, line)
      customer = customer_for(row.fetch(:name))
      total = Integer(row[:total], exception: false) || 0
      order = customer.orders.find_or_initialize_by(note: row[:note])
      order.total = [order.total.to_i, total].max
      order.placed_at ||= parse_time(row[:at])
      order.save!
      @result.created << order.id
      logger.debug { "line #{line} -> #{order.id}" }
    end

    def customer_for(name)
      @cache[name] ||= Customer.create_with(name: name).find_or_create_by!(name: name.strip)
    end

    def parse_time(value)
      return if value.blank?

      Time.zone.parse(value)
    rescue ArgumentError
      nil
    end
  end
R
w "app/models/k_search.rb", <<~'R'
  class KSearch
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :query, :string
    attribute :from, :date
    attribute :page, :integer, default: 1
    attr_accessor :customer
    validates :query, length: { maximum: 50 }, allow_blank: true
    validate :from_in_past

    SORTS = {
      "new" => ->(scope) { scope.order(created_at: :desc) },
      "old" => ->(scope) { scope.order(:created_at) }
    }.freeze

    def results(sort = "new")
      return Order.none unless valid?

      scope = Order.all
      scope = scope.where(customer: customer) if customer
      scope = scope.where("note LIKE :q", q: "%#{query}%") if query.present?
      scope = scope.where(created_at: from.beginning_of_day..) if from
      SORTS.fetch(sort, SORTS["new"]).call(scope).offset(offset).limit(per)
    end

    def any? = results.exists?

    def summary
      parts = []
      parts << "query: #{query}" if query.present?
      parts << "from: #{from.iso8601}" if from
      parts.empty? ? "everything" : parts.join(", ")
    end

    def to_query = attributes.compact_blank.transform_keys(&:to_sym).except(:page).to_query

    private

    def per = 20
    def offset = (page.to_i - 1) * per

    def from_in_past
      errors.add(:from, :invalid) if from&.future?
    end
  end
R
