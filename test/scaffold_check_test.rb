# frozen_string_literal: true

require "test_helper"

# What the check says of a controller as Rails' scaffold writes it, with its
# pages: a callback finds the record for some actions, and `new` makes one.
# Each line that ends in `# raises` or `<%# raises %>` fails when it runs.
class ScaffoldCheckTest < Minitest::Test
  CONTROLLER = <<~RUBY
    class NotesController < ActionController::Base
      before_action :set_order, only: %i[show sheet update destroy]
      before_action :find_order, only: :label
      before_action :pick_order, only: :total
      before_action :ask_order, only: :ticket
      before_action :seek_order, only: :receipt
      before_action(only: :show) { fresh_when(@order) }

      def show = nil

      def new
        @order = Order.new
      end

      def card
        @order = Order.new
        redirect_to("/") and return if params[:blank]
        return if performed?

        @order = Order.find(params[:id])
      end

      def slip
        return not_found if params[:blank]

        @order = Order.last!
      end

      def sheet
        return unless params[:brief].nil?

        @order = Order.includes(:line_items).find(params[:id])
      end

      def create
        @order = Order.new(order_params)
        @order.save ? redirect_to("/") : render(:new)
      end

      def update = @order.update(order_params) ? head(:ok) : head(:bad_request)

      def destroy
        @order.destroy!
        @order.destroyy! # raises
      end

      def label
        render plain: @order.created_at.iso8601
      end

      def total
        render plain: @order.created_at.iso8601 # raises
      end

      def ticket = nil

      def receipt
        return head(:not_found) unless @order

        render plain: @order.created_at.iso8601
      end

      def index = render(json: @order.note) # raises

      private

      def not_found = render(plain: "none", status: :not_found)

      def find_order
        @order = Order.find_by(note: params[:note])
        redirect_to "/" unless @order
      end

      def ask_order
        @order = Order.find_by(id: params[:id]) || (return not_found)
      end

      def seek_order
        @order = Order.find_by(id: params[:id]) || return
      end

      def pick_order
        code = params[:note].to_s.strip
        @order = Order.find_by(note: code) || return
      end

      def set_order
        @order = Order.find(params[:id])
      end

      def order_params = params.require(:order).permit(:note, tags: [], options: {})
    end
  RUBY

  # A comment behind the code would have the handler count its line twice.
  SHOW = <<~ERB
    <%= @order.created_at.iso8601 %>
    <%# raises %><%= @order.created_att %>
    <%= [@order, 1].size %>
    <% if @order.note? %><b><%= @order.note.upcase %></b><% end %>
    <%# raises %><% if @order.note.present? %><%= @order.note.upcasee %><% end %>
    <% if @order.line_items.any? %>
      <%= @order.line_items.first.sku %>
    <% end %>
    <% if @order.line_items.none? %>
      <%= params[:note] %>
    <% else %>
      <% first = @order.line_items.first %>
      <%= first.id %> <%= line_code(first) %>
    <% end %>
    <%# raises %><%= Order.last.summary %>
    <% if (coupon = @order.coupon) && coupon.expires_on&.future? %><%= coupon.expires_on.year %><% end %>
    <% found = nil %>
    <% @order.line_items.each { |line| found = line if line.sku == "a" } %>
    <%# raises %><%= found.sku %>
  ERB

  NEW = <<~ERB
    <%= @order.note %>
    <%= @order.created_at.iso8601 %><%# raises %>
  ERB

  # The page asks first whether there is a line.
  HELPER = <<~RUBY
    module NotesHelper
      def line_code(line)
        return "new" if line.sku.empty?

        line.sku.downcase
      end
    end
  RUBY

  def test_what_the_callback_found_is_there_in_each_action_and_page_it_runs_for
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")
      FileUtils.mkdir_p([File.join(dir, "app/controllers"), File.join(dir, "app/views/notes")])
      # A service of the shop writes an @order that no text shows the class of.
      FileUtils.rm_rf(File.join(dir, "app/services"))
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :orders, only: :show\n  resources(:notes, except: :edit) { get :card, on: :member; get :sheet, on: :member; get :slip, on: :collection; get :label, on: :collection; get :total, on: :collection; get :ticket, on: :member; get :receipt, on: :member }\nend\n")
      File.write(File.join(dir, "app/controllers/notes_controller.rb"), CONTROLLER)
      File.write(File.join(dir, "app/helpers/notes_helper.rb"), HELPER)
      File.write(File.join(dir, "app/views/notes/show.html.erb"), SHOW)
      File.write(File.join(dir, "app/views/notes/new.html.erb"), NEW)
      File.write(File.join(dir, "app/views/notes/card.html.erb"), SHOW)
      %w[slip sheet ticket].each { |name| File.write(File.join(dir, "app/views/notes/#{name}.html.erb"), SHOW) }
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      { "app/controllers/notes_controller.rb" => CONTROLLER, "app/helpers/notes_helper.rb" => HELPER, "app/views/notes/show.html.erb" => SHOW, "app/views/notes/new.html.erb" => NEW, "app/views/notes/card.html.erb" => SHOW, "app/views/notes/slip.html.erb" => SHOW, "app/views/notes/sheet.html.erb" => SHOW, "app/views/notes/ticket.html.erb" => SHOW }.each do |path, text|
        raising = text.lines.each_with_index.filter_map { |line, index| index + 1 if line.include?("# raises") }
        assert_equal raising, out.lines.filter_map { Integer($1) if _1 =~ /\A#{path}:(\d+):/ }.uniq, path + out + err
      end
    end
  end
end
