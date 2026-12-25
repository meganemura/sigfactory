# frozen_string_literal: true

# A callback stops the request unless @item holds a value, so the page reads one
# wherever it is rendered after that. Each form lets the page, or another way to
# render it, run with no value:
# Rails asks each controller for an action_missing, which an initializer gives to every object.
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME", body: "render layout: false", page: "<%= item_of_NAME(@item) %>\n", files: {}, tail: "", helper: ""|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  helper #{name.capitalize}Helper\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def show\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    head :not_found unless @item\n  end\nend\n#{tail}"
  helpers = "module #{name.capitalize}Helper\n  def item_of_NAME(item)\n    $item = item\n    nil\n  end\n#{helper}end\n"
  { "app/controllers/#{name}_controller.rb" => text, "app/helpers/#{name}_helper.rb" => helpers, "app/views/#{name}/show.html.erb" => page, **files }.transform_values { _1.gsub("NAME", name) }
end
ask = ->(name, action: "show", query: "id=2", on: name) { "$item = :unset; (#{on.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\"))[2].each { } rescue $error = $!); $item" }
rows = {
  "missing" => [made.("missing", "layout false\ndef wipe = @item = nil\n", calls: ":set_NAME, :require_NAME, only: :show", files: { "config/initializers/missing_patch.rb" => "class Object\n  def action_missing(_name, *) = render(:show)\nend\n" }), ask.("missing", action: "other"), "nil"]
}
SHOP = { "config" => ["Sigfactory.check_templates = true"], "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, own)| [name, go, value, "#{(own || name).capitalize}Helper#item_of_#{own || name}(item)"] }.freeze
