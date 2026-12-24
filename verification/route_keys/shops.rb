# frozen_string_literal: true

# Writes one booted shop a form into s/, for bin/probe: a controller whose
# only route is /goods/:id, and code of the app that puts another value under
# :id by a way that names no `params` that RequestWrites counts. `real.rb`
# prints what `read_id` gives when the form runs.
#   ruby shops.rb && bin/probe --checker scarp s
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
FORMS = {
  "control" => [BASE.(), {}],
  "control_test" => [BASE.(), TEST.("get :show, params: { id: 1 }"), :test],
  "eval_local" => [BASE.(before: "eval(\"given = params; given[:id] = 1\")\n    "), {}],
  "eval_local_library" => [BASE.(before: "Swap.call(self)\n    "), { "lib/swap.rb" => SWAP.("controller.instance_eval(\"given = params; given[:id] = 1\")") }],
  "inline_local" => [BASE.(before: "render_to_string(inline: \"<% given = params %><% given[:id] = 1 %>\")\n    "), {}],
  "alias_body" => [BASE.(other: KEEP, before: "own(params)\n    "), { "app/controllers/box_controller.rb" => "class BoxController < GoodsController\n  def fill(given) = given[:id] = 1\n  alias own fill\nend\n", "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\n  resources :box, only: :show, controller: \"box\"\nend\n" }, "GET /box/1"],
  "list_body" => [BASE.(other: KEEP, before: "own(params)\n    "), { "app/controllers/box_controller.rb" => "class BoxController < GoodsController\n  %i[own].each { |name| define_method(name) { |given| given[:id] = 1 } }\nend\n", "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\n  resources :box, only: :show, controller: \"box\"\nend\n" }, "GET /box/1"],
  "header_constant" => [BASE.(before: "Swap.call(self)\n    "), { "lib/swap.rb" => SWAP.("controller.request.set_header(ActionDispatch::Http::Parameters::PARAMETERS_KEY, { id: 1 })") }],
  "other_request" => [BASE.(before: "Swap.call(self)\n    "), { "lib/swap.rb" => SWAP.("controller.request = ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/x?id[]=1\"))") }],
  "env_replaced" => [BASE.(before: "Swap.call(self)\n    "), { "lib/swap.rb" => SWAP.("controller.request.env.replace(Rack::MockRequest.env_for(\"/x?id[]=1\"))") }],
  "action_of_a_local" => [BASE.(), { "lib/direct.rb" => "class Direct\n  def call(env) = [GoodsController].map { |one| one.action(:show).call(env) }.first\nend\n" }, "Direct.new.call(Rack::MockRequest.env_for(\"/x?id[]=1\"))"],
  "render_of_a_class" => [BASE.(other: "  helper_method :good\n\n  def good = read_id\n\n", body: "render"), { "app/views/goods/show.html.erb" => "<%= good %>\n", "lib/mirror.rb" => "class Mirror\n  def call = GoodsController.render(:show)\nend\n" }, "Mirror.new.call"],
  "routes_later" => [BASE.(), { "lib/late.rb" => "class Late\n  def call = Rails.application.routes.append { get \"all\" => \"goods#show\" }\nend\n" }, "Late.new.call; Rails.application.reload_routes!; GET /all"],
  "refined" => ["module Numbers\n  refine ActionController::Parameters do\n    def [](key) = key == :id ? 1 : super\n  end\nend\n\nusing Numbers\n\n#{BASE.()}", {}],
  "hash_reopened" => [BASE.(), { "config/initializers/keys.rb" => "class ActiveSupport::HashWithIndifferentAccess\n  def [](key) = key.to_s == \"id\" ? 1 : super\nend\n" }],
  "test_two_fixtures" => [BASE.(), TEST.("get :show, params: { id: [3, 4].first(2) }"), :test],
  "test_scan" => [BASE.(), TEST.("get :show, params: { id: \"1 2\".scan(/\\d/) }"), :test],
  "test_comparison" => [BASE.(), TEST.("get :show, params: { id: 1 == 1 }"), :test],
  "test_helper_parameter" => [BASE.(), TEST.("ask([1, 2])", "  def ask(id) = get(:show, params: { id: id })\n\n"), :test],
  "test_block_parameter" => [BASE.(), TEST.("[[1, 2]].each { |ids| get :show, params: { id: ids } }"), :test],
  "test_sent_verb" => [BASE.(), TEST.("%i[get].each { |verb| public_send(verb, :show, params: { id: [1] }) }"), :test],
  "test_before_request" => [BASE.(), TEST.("@controller.send(:read_id)"), :test],
  "test_new_request" => [BASE.(), { "test/goods_reads_test.rb" => "require_relative \"test_helper\"\n\nclass GoodsReadsTest < ActiveSupport::TestCase\n  def test_read\n    one = GoodsController.new\n    one.request = ActionDispatch::TestRequest.create\n    one.send(:read_id)\n  end\nend\n" }, :test],
  "test_own_routes" => [BASE.(), { "test/all_test.rb" => "require_relative \"test_helper\"\n\nclass AllTest < ActionDispatch::IntegrationTest\n  def test_all\n    host! \"localhost\"\n    with_routing do |set|\n      set.draw { get \"all\" => \"goods#show\" }\n      get \"/all\"\n    end\n  end\nend\n" }, :test]
}.freeze
ROUTES = "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n"
INSERT = [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"], ["config/application.rb", "require_relative \"../vendor", "Dir[File.expand_path(\"../lib/*.rb\", __dir__)].each { require _1 }\n"]].freeze
Dir.mkdir("s") unless Dir.exist?("s")
FORMS.each do |name, (controller, files, run)|
  write = { "config/routes.rb" => ROUTES, "app/controllers/goods_controller.rb" => controller, **files }
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{{ "write" => write, "insert" => INSERT }.inspect}.freeze\nRUN = #{(run || "GET /goods/1").inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", \"GoodsController#read_id\"]].freeze\n")
end
