# frozen_string_literal: true

# As shops.rb, for the forms of more_ways.rb. Writes one booted shop a form into s/, for bin/probe: a controller whose
# only route is /goods/:id, and code of the app that puts another value under
# :id by a way that names no `params` that RequestWrites counts. `real.rb`
# prints what `read_id` gives when the form runs.
#   ruby more_shops.rb && bin/probe --checker scarp s
BASE = lambda do |before: "", other: "", body: "read_id\n    head :ok"|
  "class GoodsController < ActionController::Base\n#{other}  def show\n    #{before}#{body}\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n"
end
TEST = lambda do |body, other = ""|
  { "test/goods_controller_test.rb" => "require_relative \"test_helper\"\n\nclass GoodsControllerTest < ActionController::TestCase\n#{other}  def test_show\n    #{body}\n  end\nend\n" }
end
SWAP = ->(body) { "class Swap\n  def self.call(controller)\n    #{body}\n  end\nend\n" }
KEEP = "  def own(given) = given[:id]\n"
OWN = "class OwnController < GoodsController\n%s\nend\n"
# name => [controller, other files, script that runs it (nil: GET /goods/1; :test: the test)]
WAY = "module Way\n  def [](key) = key.to_s == \"id\" ? 1 : super\nend\n"
VIA = ->(body, more = "") { [BASE.(before: "Swap.call(self)\n    "), { "lib/swap.rb" => "#{more}#{SWAP.(body)}" }] }
DIRECT = ->(body) { "class Direct\n  def call(env) = #{body}\nend\n" }
BARE = "Direct.new.call(Rack::MockRequest.env_for(\"/x?id[]=1\"))"
LATE = ->(body) { [BASE.(), { "lib/late.rb" => "class Late\n  def call\n    #{body}\n  end\nend\n" }, "Rails.application.reload_routes_unless_loaded; Late.new.call; GET /all"] }
PICKS = { "test/picks_test.rb" => "require_relative \"test_helper\"\n\nclass PicksTest < ActiveSupport::TestCase\n  def picked = \"1\"\nend\n" }
FORMS = {
  "control" => [BASE.(), {}],
  "control_test" => [BASE.(), TEST.("get :show, params: { id: 1 }"), :test],
  "class_of_params" => VIA.("controller.params.class.prepend(Way)", WAY),
  "class_of_query" => VIA.("controller.request.query_parameters.class.prepend(Way)", WAY),
  "hash_prepended" => [BASE.(), { "config/initializers/way.rb" => "#{WAY}Hash.prepend(Way)\n" }],
  "const_get_params" => VIA.("ActionController.const_get(:Parameters).prepend(Way)", WAY),
  "constantize_params" => VIA.("\"ActionController::Parameters\".constantize.prepend(Way)", WAY),
  "env_variable" => VIA.("controller.request.instance_variable_set(:@env, Rack::MockRequest.env_for(\"/x?id[]=1\"))"),
  "action_sent" => [BASE.(), { "lib/direct.rb" => DIRECT.("GoodsController.public_send(:action, :show).call(env)") }, BARE],
  "action_method" => [BASE.(), { "lib/direct.rb" => DIRECT.("%i[show].map(&GoodsController.method(:action)).first.call(env)") }, BARE],
  "eval_block" => LATE.("Rails.application.routes.eval_block(proc { get \"all\" => \"goods#show\" })"),
  "mapper" => LATE.("ActionDispatch::Routing::Mapper.new(Rails.application.routes).get(\"all\" => \"goods#show\")"),
  "draw_local" => LATE.("set = Rails.application.routes\n    set.append { get \"all\" => \"goods#show\" }\n    Rails.application.reload_routes!"),
  "test_struct" => [BASE.(), TEST.("get :show, params: { id: Row.new([1, 2]).id }", "  Row = Struct.new(:id)\n"), :test],
  "test_reader" => [BASE.(), TEST.("get :show, params: { id: picked }", "  attr_reader :picked\n  setup { @picked = [1] }\n").merge(PICKS), :test],
  "test_included" => [BASE.(), TEST.("get :show, params: { id: picked }", "  include Picking\n").merge(PICKS, "app/models/picking.rb" => "module Picking\n  def picked = [1]\nend\n"), :test],
  "test_true" => [BASE.(), TEST.("get :show, params: { id: true.to_param }"), :test],
  "test_action_text" => [BASE.(), TEST.("get \"\#{:show}\", params: { id: [1] }"), :test],
  "test_action_path" => [BASE.(), TEST.("get show_path, params: { id: [1] }", "  def show_path = :show\n"), :test],
}.freeze
ROUTES = "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n"
INSERT = [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"], ["config/application.rb", "require_relative \"../vendor", "Dir[File.expand_path(\"../lib/*.rb\", __dir__)].each { require _1 }\n"]].freeze
Dir.mkdir("s") unless Dir.exist?("s")
FORMS.each do |name, (controller, files, run)|
  write = { "config/routes.rb" => ROUTES, "app/controllers/goods_controller.rb" => controller, **files }
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{{ "write" => write, "insert" => INSERT }.inspect}.freeze\nRUN = #{(run || "GET /goods/1").inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", \"GoodsController#read_id\"]].freeze\n")
end
