# Writes a case file of bin/probe for each way in which a concern's method, which a callback runs for `show`, may run in an action whose path has no `:id`.
#
#   ruby verification/concern_actions/write.rb DIR && bundle exec bin/probe --checker scarp DIR
#
# The value at run time is what Rails gives there: nil, but in the ones named (right).
DIR = ARGV.fetch(0)
ROUTES = "resources :goods, only: %i[show create]"
CONTROLLER = "class GoodsController < ActionController::Base\n  include HasGood\n  skip_forgery_protection\n%s\n  def show = head(:ok)\n  def create = %s\nend\n"
CONCERN = "module HasGood\n  extend ActiveSupport::Concern\n  included do\n    %s\n  end\n%s\n  def set_good = keep_good(params[:id])\n\n  private\n\n  def keep_good(id) = id\nend\n"
MACRO = "before_action :set_good, only: :show"
form = lambda do |name, create: "head(:ok)", more: "", macro: MACRO, head: "  private\n", routes: ROUTES, files: {}, value: "nil", concern: nil|
  shop = {
    "write" => {
      "config/routes.rb" => "Rails.application.routes.draw do\n  #{routes}\nend\n",
      "app/controllers/goods_controller.rb" => format(CONTROLLER, more, create),
      "app/controllers/concerns/has_good.rb" => concern || format(CONCERN, macro, head)
    }.merge(files),
    "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
  }
  File.write("#{DIR}/#{name.gsub(/\W+/, "_")}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nCASES = [[#{name.inspect}, nil, #{value.inspect}, \"HasGood#keep_good(id)\"]].freeze\n")
end
form["right"]
form["right, public"].then { form["right, public", head: "", value: "\"1\""] }
form["right", value: "\"1\""]
form["public_send of a computed name", head: "", create: "public_send([\"set\", \"good\"].join(\"_\"))"]
form["try of a computed name", head: "", create: "try([\"set\", \"good\"].join(\"_\"))"]
form["process another action", create: "process(:show)"]
form["process by a name of the request", create: "process(params[:to])"]
form["the action of the class", create: "GoodsController.action(:show).call(request.env)"]
form["dispatch", create: "GoodsController.dispatch(:show, request, response)"]
form["another controller's action", files: { "app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def index = GoodsController.action(\"show\").call(request.env)\nend\n" }, routes: "#{ROUTES}\n  get \"/other\", to: \"other#index\""]
form["a rack app in the routes", routes: "#{ROUTES}\n  mount ->(env) { GoodsController.action(:show).call(env) }, at: \"/all\""]
form["a method that is an action too", head: "", macro: "before_action :create_good, only: :show", routes: "resources :goods", concern: "module HasGood\n  extend ActiveSupport::Concern\n  included do\n    before_action :new, only: :show\n  end\n  def new = keep_good(params[:id])\n\n  private\n\n  def keep_good(id) = id\nend\n"]
form["process with another name", more: "  def process(name, *) = super(\"show\")\n"]
form["process with a name that is put together", more: "  def process(name, *) = super(name.sub(\"create\", \"show\"))\n"]
form["another name before the callbacks", more: "  prepend_before_action { @_action_name = \"show\" }\n"]
form["another action_name", more: "  def action_name = \"show\"\n"]
form["the callbacks run in an action", create: "begin; @_action_name = \"show\"; run_callbacks(:process_action) { 1 }; end"]
form["each callback's filter", create: "_process_action_callbacks.each { |c| instance_exec(&c.filter.to_proc) if c.filter.is_a?(Symbol) }"]
form["a rescue by a list", more: "  private_instance_methods(false).each { |n| 1 }\n  HasGood.private_instance_methods(false).grep(/set/).each { |n| rescue_from(StandardError, with: n) }\n", create: "raise(\"x\")"]
form["an action of a dynamic segment", routes: "get \"/goods/:id\", to: \"goods#show\"\n  get \"/all/:action\", controller: \"goods\""]
form["a default action", routes: "get \"/goods/:id\", to: \"goods#show\"\n  get \"/all\", to: \"goods#show\""]
form["the callback in another chain", more: "  define_callbacks :zall\n  set_callback :zall, :before, *_process_action_callbacks.map(&:filter).grep(Symbol)\n", create: "run_callbacks(:zall) { head(:ok) }"]
