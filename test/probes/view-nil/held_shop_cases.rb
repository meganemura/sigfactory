# frozen_string_literal: true

# A callback stops the request unless @item holds a value, so the page reads one
# wherever it is rendered after that. Each form lets the page, or another way to
# render it, run with no value.
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME", body: "render layout: false", page: "<%= item_of_NAME(@item) %>\n", files: {}, tail: "", helper: ""|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  helper #{name.capitalize}Helper\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def show\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    head :not_found unless @item\n  end\nend\n#{tail}"
  helpers = "module #{name.capitalize}Helper\n  def item_of_NAME(item)\n    $item = item\n    nil\n  end\n#{helper}end\n"
  { "app/controllers/#{name}_controller.rb" => text, "app/helpers/#{name}_helper.rb" => helpers, "app/views/#{name}/show.html.erb" => page, **files }.transform_values { _1.gsub("NAME", name) }
end
ask = ->(name, action: "show", query: "id=2", on: name) { "$item = :unset; (#{on.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\"))[2].each { } rescue $error = $!); $item" }
rows = {
  # Right forms: every way to the page comes after the check.
  "right" => [made.("right"), ask.("right", query: "id=1"), "7"],
  "named" => [made.("named", "def other = render(:show, layout: false)\n"), ask.("named", action: "other", query: "id=1"), "7"],
  "parted" => [made.("parted", page: "<%= render \"line\" %>\n", files: { "app/views/parted/_line.html.erb" => "<%= item_of_parted(@item) %>\n" }), ask.("parted", query: "id=1"), "7"],
  "inside" => [made.("inside", calls: ":set_NAME", body: "return head(:not_found) if @item.nil?\n    render layout: false"), ask.("inside", query: "id=1"), "7"],
  # Another way to the same page.
  "action" => [made.("action", "def other = render(:show, layout: false)\n", calls: ":set_NAME, :require_NAME, only: :show"), ask.("action", action: "other"), "nil"],
  "ahead" => [made.("ahead", "def early = (render(:show, layout: false) if params[:early])\n", calls: ":early, :set_NAME, :require_NAME"), ask.("ahead", query: "early=1"), "nil"],
  "rescued" => [made.("rescued", "rescue_from(ArgumentError) { render(:show, layout: false) }\ndef fails = raise(ArgumentError)\n", calls: ":set_NAME, :require_NAME, only: :show"), ask.("rescued", action: "fails"), "nil"],
  "handled" => [made.("handled", "rescue_from ArgumentError, with: :page\ndef fails = raise(ArgumentError)\ndef page = render(:show, layout: false)\n", calls: ":set_NAME, :require_NAME, only: :show"), ask.("handled", action: "fails"), "nil"],
  "afar" => [made.("afar", files: { "app/controllers/afars_controller.rb" => "class AfarsController < ActionController::Base\n  helper AfarHelper\n  def index = render(template: \"afar/show\", layout: false)\nend\n" }), ask.("afar", action: "index", on: "afars"), "nil"],
  "below" => [made.("below", files: { "app/controllers/belows_controller.rb" => "class BelowsController < BelowController\n  skip_before_action :require_below\nend\n" }), ask.("below", on: "belows"), "nil"],
  "renderer" => [made.("renderer", files: { "app/models/renderer_page.rb" => "class RendererPage\n  def self.text = RendererController.renderer.render(:show, layout: false)\nend\n" }), "$item = :unset; (RendererPage.text rescue $error = $!); $item", "nil"],
  "shared" => [made.("shared", "def other = render(:other, layout: false)\n", calls: ":set_NAME, :require_NAME, only: :show", page: "<%= render \"line\" %>\n", files: { "app/views/shared/_line.html.erb" => "<%= item_of_shared(@item) %>\n", "app/views/shared/other.html.erb" => "<%= render \"line\" %>\n" }), ask.("shared", action: "other"), "nil"],
  "wrapped" => [made.("wrapped", "def other = render(plain: \"a\", layout: \"wrapped\")\ndef bare = render(html: \"a\", layout: \"wrapped\")\n", calls: ":set_NAME, :require_NAME, only: :show", page: "a\n", body: "render layout: \"wrapped\"", files: { "app/views/layouts/wrapped.html.erb" => "<%= item_of_wrapped(@item) %><%= yield %>\n" }), ask.("wrapped", action: "bare"), "nil"],
  # The action itself loses the value before the page runs.
  "cleared" => [made.("cleared", body: "@item = nil if params[:lose]\n    render layout: false"), ask.("cleared", query: "id=1&lose=1"), "nil"],
  "method" => [made.("method", body: "lose\n    render layout: false").transform_values { _1.sub("  private\n", "  private\n\n  def lose = @item = nil\n") }, ask.("method", query: "id=1"), "nil"],
  "format" => [made.("format", "layout false\n", body: "respond_to do |format|\n      @item = nil\n      format.html\n    end"), ask.("format", query: "id=1"), "nil"],
  "arm" => [made.("arm", "layout false\n", body: "respond_to do |format|\n      format.html { @item = nil }\n    end"), ask.("arm", query: "id=1"), "nil"],
  "argument" => [made.("argument", body: "render(:show, layout: false, locals: { a: (@item = nil) })"), ask.("argument", query: "id=1"), "nil"],
  "named_set" => [made.("setter", body: "instance_variable_set(:@item, nil)\n    render layout: false"), ask.("setter", query: "id=1"), "nil", "setter"],
  "returned" => [made.("returned", "layout false\n", calls: ":set_NAME", body: "return if params[:early]\n    head(:not_found) unless @item"), ask.("returned", query: "early=1"), "nil"],
  "twice" => [made.("twice", "around_action :again\ndef again\n  yield\nrescue ArgumentError\n  self.response_body = nil\n  yield\nend\n", calls: ":set_NAME, :require_NAME", body: "if params[:lose] && @item\n      @item = nil\n      raise ArgumentError\n    end\n    render layout: false"), ask.("twice", query: "id=1&lose=1"), "nil"],
  # The view loses it: a helper writes the view's own variable.
  "viewed" => [made.("viewed", page: "<% lose_viewed %><%= item_of_viewed(@item) %>\n", helper: "  def lose_viewed = @item = nil\n"), ask.("viewed", query: "id=1"), "nil"],
  # Rails renders a page that has no action of its name.
  "actionless" => [made.("actionless", "layout false\n", calls: ":set_NAME, :require_NAME, only: :show", page: "a\n", files: { "app/views/actionless/extra.html.erb" => "<%= item_of_actionless(@item) %>\n" }), ask.("actionless", action: "extra"), "nil"],
  "false" => [made.("falsy").transform_values { _1.sub("? 7 : nil", "? 7 : (params[:id] == \"3\" ? false : nil)").sub("unless @item", "if @item.nil?") }, ask.("falsy", query: "id=3"), "false", "falsy"]
}
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, own)| [name, go, value, "#{(own || name).capitalize}Helper#item_of_#{own || name}(item)"] }.freeze
