# frozen_string_literal: true
eval(File.read(File.join(__dir__, "far.rb")).split("FAR = {").first.sub("  private def zone_name = @zone\\n", ""))

# A page, a partial and a layout that read @zone, and a way to run each
# ahead of the callback that writes it.
C = ->(more = "", show = "") { "class HeldController < ActionController::Base\n  include HeldZoned\n#{more.gsub(/^/, "  ")}\n  def show\n    #{show}\n  end\nend\n" }
PAGE = { "app/views/held/show.html.erb" => "<p><%= @zone.upcase rescue 1 %></p>\n" }
LAY = { "app/views/layouts/held.html.erb" => "<b><%= @zone %></b><%= yield %>\n", "app/views/held/gate.html.erb" => "gate\n", "app/views/held/show.html.erb" => "a\n" }
OF = ->(more = "", show = "", files = PAGE) { files.merge("app/controllers/held_controller.rb" => C.(more, show)) }
FAR = {
  "p_control" => [OF.(), GET],
  "p_layout_control" => [OF.("layout \"held\"", "", LAY), GET],
  "p_gate" => [OF.("prepend_before_action { render :show }"), GET],
  "p_gate_method" => [OF.("prepend_before_action :gate\nprivate def gate = render(\"held/show\")"), GET],
  "p_gate_respond" => [OF.("prepend_before_action :gate\nprivate def gate = respond_to { |f| f.html }"), GET],
  "p_gate_default" => [OF.("prepend_before_action :gate\nprivate def gate = default_render"), GET],
  "p_gate_to_string" => [OF.("prepend_before_action :gate\nprivate def gate = render_to_string"), GET],
  "p_gate_super" => [OF.("prepend_before_action :gate\nprivate def gate = send(:render, \"held/show\")"), GET],
  "p_layout_gate" => [OF.("layout \"held\"\nprepend_before_action :gate\nprivate def gate = render(:gate)", "", LAY), GET],
  "p_layout_rescue" => [OF.("layout \"held\"\nrescue_from(KeyError) { render(:gate) }\nprepend_before_action { raise KeyError }", "", LAY), GET],
  "p_layout_respond" => [OF.("layout \"held\"\nprepend_before_action :gate, only: :show\nprivate def gate = respond_to { |f| f.html { render html: \"a\", layout: true } }", "", LAY), GET],
  "p_renderer" => [OF.().merge("app/models/more.rb" => "class More\n  def run = HeldController.render(:show)\nend\n"), "More.new.run"],
  "p_renderer_template" => [OF.().merge("app/models/more.rb" => "class More\n  def run = ActionController::Base.render(template: \"held/show\")\nend\n"), "More.new.run"],
  "p_renderer_new" => [OF.().merge("app/models/more.rb" => "class More\n  def run = HeldController.renderer.new.then { |r| r.render(:show) }\nend\n"), "More.new.run"],
  "p_action_view" => [OF.().merge("app/models/more.rb" => "class More\n  def run = ActionView::Base.with_empty_template_cache.with_view_paths(ActionController::Base.view_paths).render(template: \"held/show\")\nend\n"), "More.new.run"],
  "p_partial" => [OF.("", "", { "app/views/held/_zone.html.erb" => "<p><%= @zone %></p>\n", "app/views/held/show.html.erb" => "<%= render \"zone\" %>\n" }).merge("app/models/more.rb" => "class More\n  def run = HeldController.render(partial: \"held/zone\")\nend\n"), "More.new.run"],
  "p_child_skip" => [OF.().merge("app/controllers/small_controller.rb" => "class SmallController < HeldController\n  skip_before_action :set_zone\nend\n"), ON.("SmallController")],
  "p_child_early" => [OF.().merge("app/controllers/small_controller.rb" => "class SmallController < HeldController\n  prepend_before_action { render :show }\nend\n"), ON.("SmallController")],
  "p_child_action" => [OF.().merge("app/controllers/small_controller.rb" => "class SmallController < HeldController\n  skip_before_action :set_zone, only: :other\n  def other = render(\"show\")\nend\n"), "SmallController.action(:other).call(Rack::MockRequest.env_for(\"/\"))"],
  "p_child_inherit" => [OF.().merge("app/controllers/small_controller.rb" => "class SmallController < HeldController\n  skip_before_action :set_zone, only: :other\n  def other = render(action: params[:a] || \"show\")\nend\n"), "SmallController.action(:other).call(Rack::MockRequest.env_for(\"/\"))"],
  "p_only_action" => [OF.("alias index show\nskip_before_action :set_zone, only: :index", "render :show"), "HeldController.action(:index).call(Rack::MockRequest.env_for(\"/\"))"],
  "p_anonymous" => [OF.().merge("app/models/more.rb" => "class More\n  def self.small = Class.new(HeldController) { skip_before_action :set_zone }\nend\n"), ON.("More.small")],
  "p_error" => [OF.("rescue_from(KeyError) { render(:show, status: 404) }\nprepend_before_action { raise KeyError }"), GET],
  "p_foreign" => [OF.().merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def show = render(\"held/show\")\nend\n"), ON.("OtherController")],
  "p_prefix" => [OF.().merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def self.controller_path = \"held\"\n  def show = nil\nend\n"), ON.("OtherController")],
  "p_prefixes" => [OF.().merge("app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def self.local_prefixes = [\"held\"]\n  def show = nil\nend\n"), ON.("OtherController")]
}.freeze
