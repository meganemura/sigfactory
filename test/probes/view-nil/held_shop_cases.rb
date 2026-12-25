# frozen_string_literal: true

# A callback stops the request unless @item holds a value, so the page reads one
# wherever it is rendered after that. Each form lets the page, or another way to
# render it, run with no value. The first eleven are right.
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME", body: "render layout: false", page: "<%= item_of_NAME(@item) %>\n", files: {}, tail: "", helper: ""|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  helper #{name.capitalize}Helper\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def show\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    head :not_found unless @item\n  end\nend\n#{tail}"
  helpers = "module #{name.capitalize}Helper\n  def item_of_NAME(item)\n    $item = item\n    nil\n  end\n#{helper}end\n"
  { "app/controllers/#{name}_controller.rb" => text, "app/helpers/#{name}_helper.rb" => helpers, "app/views/#{name}/show.html.erb" => page, **files }.transform_values { _1.gsub("NAME", name) }
end
ask = ->(name, action: "show", query: "id=2", on: name) { "$item = :unset; (#{on.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\"))[2].each { } rescue $error = $!); $item" }
rows = {
  "right" => [made.("right"), ask.("right", query: "id=1"), "7"],
  "named" => [made.("named", "def other = render(:show, layout: false)\n"), ask.("named", action: "other", query: "id=1"), "7"],
  "parted" => [made.("parted", page: "<%= render \"line\" %>\n", files: { "app/views/parted/_line.html.erb" => "<%= item_of_parted(@item) %>\n" }), ask.("parted", query: "id=1"), "7"],
  "inside" => [made.("inside", calls: ":set_NAME", body: "return head(:not_found) if @item.nil?\n    render layout: false"), ask.("inside", query: "id=1"), "7"],
  "called" => [made.("called", calls: ":set_NAME", body: "@item.bit_length\n    render layout: false"), ask.("called", query: "id=1"), "7"],
  "routeless" => [made.("routeless", body: "render :plain, layout: false", files: { "app/views/routeless/plain.html.erb" => "<%= item_of_routeless(@item) %>\n" }, page: "a\n"), ask.("routeless", query: "id=1"), "7"],
  "titled" => [made.("titled", calls: ":set_NAME, :require_NAME, :set_own", body: "render layout: false").transform_values { _1.sub("  private\n", "  private\n\n  def set_own = instance_variable_set(\"@\#{own_name}\", nil)\n  def own_name = self.class.to_s.remove(\"Controller\").underscore\n") }, ask.("titled", query: "id=1"), "7"],
  "guest" => [made.("guest", files: { "app/controllers/guests_controller.rb" => "class GuestsController < ActionController::Base\n  helper GuestHelper\n  before_action { head(:not_found) if params[:id] == \"2\" }\n  def index\n    @item = 7\n    render template: \"guest/show\", layout: false\n  end\nend\n",
                                      "app/models/shelf_label.rb" => "class ShelfLabel < ApplicationRecord\n  self.abstract_class = true\n  scope :late, -> { set_guest }\n  def self.set_guest = all\nend\n" }), ask.("guest", action: "index", query: "id=1", on: "guests"), "7"],
  "scripted" => [made.("scripted", files: { "bin/announce" => "#!/usr/bin/env ruby\n\ndef announcing(message)\n  puts message\n  yield\nend\n\nannouncing(\"ready\") { puts 1 }\n" }), ask.("scripted", query: "id=1"), "7"],
  "listed" => [made.("listed", "def index\n  @customers = Customer.all\n  render layout: false\nend\n", calls: ":set_NAME, :require_NAME, only: :show", page: "<%= render \"line\" %>\n", files: { "app/views/listed/_line.html.erb" => "<%= item_of_listed(@item) %>\n", "app/views/listed/index.html.erb" => "<%= render @customers %>\n", "app/controllers/shelves_controller.rb" => "class ShelvesController < ActionController::Base\nend\n" }).transform_values { _1.sub("ListedController < ActionController::Base", "ListedController < ShelvesController") }, ask.("listed", query: "id=1"), "7"],
  "patched" => [made.("patched", files: { "config/initializers/page_store.rb" => "ActiveSupport.on_load(:action_controller) do\n  class PageStore\n    module Quiet\n      def cache(...) = super\n    end\n    prepend Quiet\n\n    def cache(...) = nil\n  end\nend\n" }), ask.("patched", query: "id=1"), "7"],
  "answered" => [made.("answered", calls: ":set_NAME", body: "@item.to_s\n    render layout: false"), ask.("answered"), "nil"],
  "boxed" => [made.("boxed", "layout false\nprepend BoxPatch::Wipes\n", body: "", files: { "config/initializers/box_patch.rb" => "class BoxPatch\n  module Wipes\n    def default_render(*)\n      @item = nil\n      super\n    end\n  end\nend\n" }), ask.("boxed", query: "id=1"), "nil"],
  "saved" => [made.("saved", calls: ":set_NAME", body: "(@item.bit_length rescue 1)\n    render layout: false"), ask.("saved"), "nil"],
  "item" => [made.("item", calls: ":set_NAME, :require_NAME, :set_own", body: "render layout: false").transform_values { _1.sub("  private\n", "  private\n\n  def set_own = instance_variable_set(\"@\#{own_name}\", nil)\n  def own_name = self.class.to_s.remove(\"Controller\").underscore\n") }, ask.("item", query: "id=1"), "nil"],
  "routed" => [made.("routed", "layout false\n", calls: ":set_NAME, :require_NAME, only: :show", body: "render :plain", files: { "app/views/routed/plain.html.erb" => "<%= item_of_routed(@item) %>\n" }, page: "a\n"), ask.("routed", action: "plain"), "nil"],
  "late" => [made.("late", calls: ":set_NAME", body: "LateNil.open if params[:open]\n    @item.pred\n    render layout: false", files: { "app/models/late_nil.rb" => "class LateNil\n  def self.open = NilClass.define_method(:pred) { nil }\nend\n" }), "#{ask.("late", query: "id=2&open=1")}.tap { NilClass.remove_method(:pred) }", "nil"],
  "ahead" => [made.("ahead", "def early = (render(:show, layout: false) if params[:early])\n", calls: ":early, :set_NAME, :require_NAME"), ask.("ahead", query: "early=1"), "nil"],
  "handled" => [made.("handled", "rescue_from ArgumentError, with: :page\ndef fails = raise(ArgumentError)\ndef page = render(:show, layout: false)\n", calls: ":set_NAME, :require_NAME, only: :show"), ask.("handled", action: "fails"), "nil"],
  "afar" => [made.("afar", files: { "app/controllers/afars_controller.rb" => "class AfarsController < ActionController::Base\n  helper AfarHelper\n  def index = render(template: \"afar/show\", layout: false)\nend\n" }), ask.("afar", action: "index", on: "afars"), "nil"],
  "below" => [made.("below", files: { "app/controllers/belows_controller.rb" => "class BelowsController < BelowController\n  skip_before_action :require_below\nend\n" }), ask.("below", on: "belows"), "nil"],
  "cleared" => [made.("cleared", body: "@item = nil if params[:lose]\n    render layout: false"), ask.("cleared", query: "id=1&lose=1"), "nil"],
  "method" => [made.("method", body: "lose\n    render layout: false").transform_values { _1.sub("  private\n", "  private\n\n  def lose = @item = nil\n") }, ask.("method", query: "id=1"), "nil"]
}
SHOP = { "config" => ["Sigfactory.check_templates = true"], "insert" => [["config/routes.rb", "  resources :orders", "  get \"routed/plain\", to: \"routed#plain\"\n"]], "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, own)| [name, go, value, "#{(own || name).capitalize}Helper#item_of_#{own || name}(item)"] }.freeze
