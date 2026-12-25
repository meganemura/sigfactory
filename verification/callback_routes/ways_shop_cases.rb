# frozen_string_literal: true

# Ways to run a method that a callback runs for some actions, from another action: `create`, whose route has no :id.
# `own_*` keep the method in the controller, as main reads it today; `shared_*` keep it in a concern.
# One form a shop (ONLY). $goods is what the method was handed.
READER = "def set_good = keep_good(params[:id])\n\n  def keep_good(id) = ($goods = id)"
controller = lambda do |line, create, more = "", shared: false|
  if shared
    { "app/controllers/concerns/set_good.rb" => "module SetGood\n  extend ActiveSupport::Concern\n\n  included do\n    #{line}\n  end\n\n  private\n\n  #{READER}\nend\n",
      "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  include SetGood\n#{more}\n  def show = head(:ok)\n  def create\n    #{create}\n    head(:ok)\n  end\nend\n" }
  else
    { "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  #{line}\n#{more}\n  def show = head(:ok)\n  def create\n    #{create}\n    head(:ok)\n  end\n\n  private\n\n  #{READER}\nend\n" }
  end
end
loader = { "app/models/loader.rb" => "class Loader\n  def initialize(page) = @page = page\n  def load(name) = @page.send(\"set_\#{name}\")\nend\n" }
only = "before_action :set_good, only: :show"
forms = {
  "right" => [[only, "1"], {}],
  "send_by_another" => [[only, "Loader.new(self).load(\"good\")"], loader],
  "send_by_another_symbol" => [[only, "Loader.new(self).load(:good)"], { "app/models/loader.rb" => "class Loader < SimpleDelegator\n  def load(name) = __getobj__.__send__([\"set\", name].join(\"_\"))\nend\n" }],
  "tap_send" => [[only, "tap { |page| page.send(%w[set good].join(\"_\")) }"], {}],
  "action_name" => [[only, "1", "  prepend_before_action { self.action_name = \"show\" }\n"], {}],
  "action_name_def" => [[only, "1", "  def action_name = \"show\"\n"], {}],
  "by_the_environment" => [["before_action :set_good, only: (Rails.env.development? ? %i[show] : %i[show create])", "1"], {}],
  "by_the_environment_line" => [["#{only}\n  before_action(:set_good, only: %i[show create]) unless Rails.env.development?", "1"], {}],
  "callbacks_again" => [[only, "1", "  before_action { @_action_name = \"show\"; run_callbacks(:process_action) { } if request.post? && !$ran && ($ran = true) }\n"], {}]
}
FORMS = forms.flat_map { |name, (args, more)| [["own_#{name}", controller.(*args).merge(more)], ["shared_#{name}", controller.(*args, shared: true).merge(more)]] }
  .to_h { |name, files| [name, [files.merge("config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n"), "Rails.application.call(Rack::MockRequest.env_for(\"/goods\", method: \"POST\", \"HTTP_HOST\" => \"localhost\")).then { |s, _, b| s == 200 ? $goods : [s, b.each.first.to_s[0, 200]] }", name.end_with?("right") ? ":unset" : "nil"]] }.freeze
form = ENV.fetch("ONLY", "own_right")
SEED = "$goods = :unset"
SHOP = { "write" => FORMS.fetch(form)[0], "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]] }.freeze
value = form.end_with?("right") ? "\"1\"" : "nil"
CASES = [["way_#{form}", value, value, "#{form.start_with?("own") ? "GoodsController" : "SetGood"}#keep_good(id)"]].freeze
