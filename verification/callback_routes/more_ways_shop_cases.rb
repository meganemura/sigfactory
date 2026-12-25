# frozen_string_literal: true

# More ways to run a concern's callback method where the route has no :id. The method and its line sit in the concern
# SetGood; one form a shop (ONLY). $goods is what the method was handed.
READER = "def set_good = keep_good(params[:id])\n\n  def keep_good(id) = ($goods = id)"
PLAIN = "before_action :set_good, only: :show"
concern = ->(line, more = "") { "module SetGood\n  extend ActiveSupport::Concern\n\n  included do\n    #{line}\n  end\n#{more}\n  private\n\n  #{READER}\nend\n" }
goods = ->(create, more = "", mixin: "include SetGood") { "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  #{mixin}\n#{more}\n  def show = head(:ok)\n  def create\n    #{create}\n    head(:ok) unless performed?\n  end\nend\n" }
form = lambda do |line: PLAIN, create: "1", more: "", inside: "", mixin: "include SetGood", files: {}, routes: "", go: ["POST", "/goods"], value: "nil"|
  { value:, go:, write: { "app/controllers/concerns/set_good.rb" => concern.(line, inside), "app/controllers/goods_controller.rb" => goods.(create, more, mixin:),
                          "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\n#{routes}end\n" }.merge(files) }
end
other = ->(name, body, parent = "ActionController::Base") { { "app/controllers/#{name}_controller.rb" => "class #{name.capitalize}Controller < #{parent}\n  skip_forgery_protection\n#{body}\nend\n" } }
FORMS = {
  "right" => form.(go: ["GET", "/goods/1"], value: "\"1\""),
  "aliased" => form.(create: "again", more: "  alias_method :again, :set_good\n"),
  "aliased_inside" => form.(create: "again", inside: "  def again = set_good\n"),
  "method_object" => form.(create: "method(:set_good).call"),
  "bound" => form.(create: "SetGood.instance_method(:set_good).bind_call(self)"),
  "listed" => form.(create: "%i[set_good].each { |name| send(name) }"),
  "symbol_to_proc" => form.(create: "[self].each(&:again)", inside: "  def again = send(:set_good)\n"),
  "grep_names" => form.(create: "SetGood.private_instance_methods.grep(/set/).each { |name| send(name) }"),
  "computed_public" => form.(create: "public_send(params.fetch(:verb, \"again\"))", more: "  def again = set_good\n"),
  "process_show" => form.(create: "process(:show); self.response_body = nil"),
  "process_action_show" => form.(create: "self.class.new.tap { |page| page.set_request!(request); page.set_response!(ActionDispatch::Response.new); page.process(\"show\") }"),
  "own_name" => form.(more: "  def process_action(*args)\n    @_action_name = \"show\"\n    super\n  end\n"),
  "instance_variable_name" => form.(more: "  prepend_before_action { instance_variable_set(:@_action_name, \"show\") }\n"),
  "with_options" => form.(line: "with_options(only: %i[show create]) { before_action :set_good }"),
  "with_options_line" => form.(line: "with_options(if: -> { true }) { before_action :set_good, only: :show }", more: "  before_action :set_good, only: :create\n"),
  "in_a_loop" => form.(line: "[:show, :create].each { |name| before_action :set_good, only: name }"),
  "line_in_controller" => form.(more: "  before_action :set_good, only: %i[show create]\n"),
  "line_as_block" => form.(more: "  before_action(only: :create) { set_good }\n"),
  "line_as_string" => form.(more: "  before_action \"set_good\".to_sym, only: :create\n"),
  "after_line" => form.(more: "  after_action :set_good, only: :create\n"),
  "callback_macro" => form.(more: "  set_callback :process_action, :before, :set_good\n"),
  "late_line" => form.(files: { "app/models/adder.rb" => "class Adder\n  def self.go(page) = page.before_action(:set_good, only: %i[show create])\nend\n" }, more: "  Adder.go(self) if Rails.env.production? || ENV[\"LATE\"]\n"),
  "helper_method" => form.(create: "render(inline: \"<% set_good %>x\")", more: "  helper_method :set_good\n"),
  "helper_send" => form.(create: "render(inline: \"<% controller.send(:set_good) %>x\")"),
  "layout_name" => form.(create: "render(inline: \"x\", layout: true)", more: "  layout :set_good\n"),
  "rescued" => form.(create: "raise ArgumentError", more: "  rescue_from ArgumentError, with: :found\n  def found(*) = (set_good; head(:ok))\n"),
  "rescued_with" => form.(create: "raise ArgumentError", more: "  rescue_from ArgumentError, with: :set_good\n"),
  "if_condition" => form.(more: "  before_action -> { 1 }, if: :set_good\n"),
  "except_list" => form.(line: "before_action :set_good, except: :show"),
  "only_empty" => form.(line: "before_action :set_good, only: []"),
  "only_nil" => form.(line: "before_action :set_good, only: nil"),
  "only_string" => form.(line: "before_action :set_good, only: \"create\""),
  "only_constant" => form.(line: "before_action :set_good, only: ACTIONS", more: "", mixin: "ACTIONS = %i[show create].freeze\n  include SetGood", files: {}).then { |given| given.merge(write: given[:write].merge("app/controllers/concerns/set_good.rb" => given[:write]["app/controllers/concerns/set_good.rb"].sub("ACTIONS", "self::ACTIONS"))) },
  "only_and_if" => form.(line: "before_action :set_good, only: :show, if: :fine", inside: "  def fine = (set_good; true)\n", more: "  before_action :fine\n"),
  "other_controller" => form.(files: other.("wares", "  include SetGood\n  def show = head(:ok)"), routes: "  get \"/wares\", to: \"wares#show\"\n", go: ["GET", "/wares"]),
  "other_key" => form.(files: other.("wares", "  include SetGood\n  def show = head(:ok)"), routes: "  get \"/wares/:ware_id\", to: \"wares#show\"\n", go: ["GET", "/wares/3"]),
  "child_route" => form.(files: other.("wares", "", "GoodsController"), routes: "  get \"/wares\", to: \"wares#show\"\n", go: ["GET", "/wares"]),
  "default_action" => form.(routes: "  get \"/some/:action\", controller: \"goods\"\n", go: ["GET", "/some/show"]),
  "optional_key" => form.(routes: "  get \"/some(/:id)\", to: \"goods#show\"\n", go: ["GET", "/some"]),
  "mounted" => form.(routes: "  mount GoodsController.action(:show), at: \"/raw\"\n", go: ["GET", "/raw"]),
  "direct_action" => form.(files: { "app/models/runner.rb" => "class Runner\n  def self.go = GoodsController.action(:show).call(Rack::MockRequest.env_for(\"/\"))\nend\n" }, go: nil),
  "prepended_module" => form.(mixin: "prepend SetGood", create: "set_good"),
  "extended_object" => form.(create: "Object.new.extend(SetGoodCopy).go(self)", files: { "app/models/set_good_copy.rb" => "module SetGoodCopy\n  def go(page) = page.instance_eval { set_good }\nend\n" }),
  "override_super" => form.(create: "set_good", more: "  def set_good = super\n"),
  "missing_action" => form.(create: "1", more: "  def action_missing(name) = (set_good; head(:ok))\n", routes: "  get \"/lost\", to: \"goods#lost\"\n", go: ["GET", "/lost"]),
  "action_methods" => form.(line: "before_action :set_good, only: :show", create: "1", more: "  def method_for_action(name) = name == \"create\" ? \"show\" : super\n  before_action(only: :create) { set_good }\n"),
  "params_changed" => form.(go: ["GET", "/goods/1"], more: "  prepend_before_action { params.delete(:id) }\n"),
  "params_replaced" => form.(go: ["GET", "/goods/1"], more: "  prepend_before_action { self.params = {} }\n"),
  "forwarded" => form.(create: "GoodsController.dispatch(:show, request, ActionDispatch::Response.new)")
}.transform_values do |given|
  verb, path = given[:go]
  ask = path ? "Rails.application.call(Rack::MockRequest.env_for(#{path.inspect}, method: #{verb.inspect}, \"HTTP_HOST\" => \"localhost\"))" : "Runner.go"
  [given[:write], "#{ask}; $given = $goods", given[:value]]
end
name = ENV.fetch("ONLY", "right")
picked = FORMS.fetch(name)
SEED = "ENV[\"LATE\"] = \"1\"; $goods = :unset"
SHOP = { "write" => picked[0], "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]] }.freeze
CASES = [["way_#{name}", picked[2], picked[2], "SetGood#keep_good(id)"]].freeze
