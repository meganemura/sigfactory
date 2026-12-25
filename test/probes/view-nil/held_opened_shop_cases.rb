# frozen_string_literal: true

# A callback stops the request unless @item holds a value, so the page reads one
# wherever it is rendered after that. Each form lets the page, or another way to
# render it, run with no value:
# a class of Rails that has the controller at hand, opened in an initializer, calls the controller's own method.
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME", body: "render layout: false", page: "<%= item_of_NAME(@item) %>\n", files: {}, tail: "", helper: ""|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  helper #{name.capitalize}Helper\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def show\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    head :not_found unless @item\n  end\nend\n#{tail}"
  helpers = "module #{name.capitalize}Helper\n  def item_of_NAME(item)\n    $item = item\n    nil\n  end\n#{helper}end\n"
  { "app/controllers/#{name}_controller.rb" => text, "app/helpers/#{name}_helper.rb" => helpers, "app/views/#{name}/show.html.erb" => page, **files }.transform_values { _1.gsub("NAME", name) }
end
ask = ->(name, action: "show", query: "id=2", on: name) { "$item = :unset; (#{on.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\"))[2].each { } rescue $error = $!); $item" }
rows = {
  "opened" => [made.("opened", "layout false\ndef wipe = @item = nil\n", body: "", files: { "config/initializers/view_patch.rb" => "ActiveSupport.on_load(:action_view) do\n  class ActionView::TemplateRenderer\n    alias_method :render_before, :render\n    def render(context, options)\n      context.controller.wipe if context.controller.respond_to?(:wipe)\n      render_before(context, options)\n    end\n  end\nend\n" }), ask.("opened", query: "id=1"), "nil"]
}
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, own)| [name, go, value, "#{(own || name).capitalize}Helper#item_of_#{own || name}(item)"] }.freeze
