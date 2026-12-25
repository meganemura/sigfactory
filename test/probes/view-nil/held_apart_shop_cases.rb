# frozen_string_literal: true

# A callback stops the request unless @item holds a value, so the page reads one
# wherever it is rendered after that. Each form lets the page, or another way to
# render it, run with no value. Some of these close the rule for the whole app,
# so the right forms stand in held_shop_cases.rb alone.
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME", body: "render layout: false", page: "<%= item_of_NAME(@item) %>\n", files: {}, tail: "", helper: ""|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  helper #{name.capitalize}Helper\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def show\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    head :not_found unless @item\n  end\nend\n#{tail}"
  helpers = "module #{name.capitalize}Helper\n  def item_of_NAME(item)\n    $item = item\n    nil\n  end\n#{helper}end\n"
  { "app/controllers/#{name}_controller.rb" => text, "app/helpers/#{name}_helper.rb" => helpers, "app/views/#{name}/show.html.erb" => page, **files }.transform_values { _1.gsub("NAME", name) }
end
ask = ->(name, action: "show", query: "id=2", on: name) { "$item = :unset; (#{on.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\"))[2].each { } rescue $error = $!); $item" }
rows = {
  "rescued" => [made.("rescued", "rescue_from(ArgumentError) { render(:show, layout: false) }\ndef fails = raise(ArgumentError)\n", calls: ":set_NAME, :require_NAME, only: :show"), ask.("rescued", action: "fails"), "nil"],
  "renderer" => [made.("renderer", files: { "app/models/renderer_page.rb" => "class RendererPage\n  def self.text = RendererController.renderer.render(:show, layout: false)\nend\n" }), "$item = :unset; (RendererPage.text rescue $error = $!); $item", "nil"],
  "shared" => [made.("shared", "def other = render(:other, layout: false)\n", calls: ":set_NAME, :require_NAME, only: :show", page: "<%= render \"line\" %>\n", files: { "app/views/shared/_line.html.erb" => "<%= item_of_shared(@item) %>\n", "app/views/shared/other.html.erb" => "<%= render \"line\" %>\n" }), ask.("shared", action: "other"), "nil"],
  "wrapped" => [made.("wrapped", "def other = render(plain: \"a\", layout: \"wrapped\")\ndef bare = render(html: \"a\", layout: \"wrapped\")\n", calls: ":set_NAME, :require_NAME, only: :show", page: "a\n", body: "render layout: \"wrapped\"", files: { "app/views/layouts/wrapped.html.erb" => "<%= item_of_wrapped(@item) %><%= yield %>\n" }), ask.("wrapped", action: "bare"), "nil"],
  "arm" => [made.("arm", "layout false\n", body: "respond_to do |format|\n      format.html { @item = nil }\n    end"), ask.("arm", query: "id=1"), "nil"],
  "argument" => [made.("argument", body: "render(:show, layout: false, locals: { a: (@item = nil) })"), ask.("argument", query: "id=1"), "nil"],
  "returned" => [made.("returned", "layout false\n", calls: ":set_NAME", body: "return if params[:early]\n    head(:not_found) unless @item"), ask.("returned", query: "early=1"), "nil"],
  "twice" => [made.("twice", "around_action :again\ndef again\n  yield\nrescue ArgumentError\n  self.response_body = nil\n  yield\nend\n", calls: ":set_NAME, :require_NAME", body: "if params[:lose] && @item\n      @item = nil\n      raise ArgumentError\n    end\n    render layout: false"), ask.("twice", query: "id=1&lose=1"), "nil"],
  "actionless" => [made.("actionless", "layout false\n", calls: ":set_NAME, :require_NAME, only: :show", page: "a\n", files: { "app/views/actionless/extra.html.erb" => "<%= item_of_actionless(@item) %>\n", "app/models/extra_page.rb" => "class ExtraPage\n  def self.show(env) = ActionlessController.action(:extra).call(env)\nend\n" }), ask.("actionless", action: "extra"), "nil"],
  "false" => [made.("falsy").transform_values { _1.sub("? 7 : nil", "? 7 : (params[:id] == \"3\" ? false : nil)").sub("unless @item", "if @item.nil?") }, ask.("falsy", query: "id=3"), "false", "falsy"]
}
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, own)| [name, go, value, "#{(own || name).capitalize}Helper#item_of_#{own || name}(item)"] }.freeze
