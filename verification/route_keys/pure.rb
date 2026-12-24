# frozen_string_literal: true

# Asks RequestWrites, with no boot, about texts that may put another value
# than the path's String under `:id`. Prints the ones it lets through.
#   bundle exec ruby -Ilib pure.rb, from a checkout of sigfactory
require "sigfactory/request_writes"
CALL = "class A\n  def show = Good.find(own(params))\n  def own(given) = given[:id]\nend\n"
TEST = ->(body, other = "") { { "test/goods_test.rb" => "class GoodsTest < ActionController::TestCase\n  tests GoodsController\n#{other}  def test_show\n    #{body}\n  end\nend\n" } }
LIB = ->(body) { { "lib/a.rb" => body } }
FORMS = {
  "eval, a local" => LIB.("eval(\"given = params; given[:id] = 1\")"),
  "class_eval text, a local" => LIB.("A.class_eval <<~R\n  def fill\n    given = params\n    given[:id] = 1\n  end\nR"),
  "inline template, a local" => LIB.("render inline: \"<% given = params %><% given[:id] = 1 %>\""),
  "eval, parentheses" => LIB.("eval(\"(params)[:id] = 1\")"),
  "eval, handed on" => LIB.("eval(\"Filler.call(params)\")"),
  "alias gives the name a body" => { "a.rb" => CALL, "b.rb" => "class B < A\n  def fill(given) = given.store(:id, 1)\n  alias own fill\nend" },
  "%i gives the name a body" => { "a.rb" => CALL, "b.rb" => "class B < A\n  %i[own].each { |n| define_method(n) { |given| given.store(:id, 1) } }\nend" },
  "%w gives the name a body" => { "a.rb" => CALL, "b.rb" => "class B < A\n  %w[own].each { |n| define_method(n) { |given| given.store(:id, 1) } }\nend" },
  "constant of the header" => LIB.("def call(env)\n  env[ActionDispatch::Http::Parameters::PARAMETERS_KEY] = { id: 1 }\nend"),
  "another request" => LIB.("class Swap\n  def self.call(controller) = controller.request = ActionDispatch::Request.new(\"QUERY_STRING\" => \"id[]=1\")\nend"),
  "set_request!" => LIB.("class Swap\n  def self.call(controller, other) = controller.set_request!(other)\nend"),
  "the request's variable" => LIB.("controller.instance_variable_set(:@_request, other)"),
  "env replaced" => LIB.("request.env.replace(Rack::MockRequest.env_for(\"/x?id[]=1\"))"),
  "env under another request" => LIB.("request.send(:initialize, Rack::MockRequest.env_for(\"/x?id[]=1\"))"),
  "action of a class in a local" => LIB.("[GoodsController].each { |one| one.action(:show).call(env) }"),
  "render outside a request" => LIB.("GoodsController.render(:show)"),
  "renderer outside a request" => LIB.("GoodsController.renderer.new.render(template: \"goods/show\")"),
  "routes drawn later" => LIB.("Rails.application.routes.append { get \"all\" => \"goods#show\" }"),
  "haml permit!" => { "app/views/a.html.haml" => "- params.permit!.merge!(id: 1)" },
  "haml several" => { "app/views/a.html.haml" => "- params[:id], other = 1, 2" },
  "test, fixtures of two" => TEST.("get :show, params: { id: goods(:one, :two) }"),
  "test, first of two" => TEST.("get :show, params: { id: Good.first(2) }"),
  "test, create_list" => TEST.("get :show, params: { id: create_list(:good, 2) }"),
  "test, scan" => TEST.("get :show, params: { id: \"1 2\".scan(/\\d/) }"),
  "test, Array()" => TEST.("get :show, params: { id: Array(1) }"),
  "test, a comparison" => TEST.("get :show, params: { id: 1 == 1 }"),
  "test, not" => TEST.("get :show, params: { id: !nil }"),
  "test, a question" => TEST.("get :show, params: { id: nil.nil? }"),
  "test, a value of a hash" => TEST.("rows = { ids: [1] }\n    get :show, params: { id: rows[:ids] }"),
  "test, parameter of a helper" => TEST.("ask([1, 2])", "  def ask(id) = get(:show, params: { id: id })\n"),
  "test, parameter of a block" => TEST.("[[1, 2]].each { |ids| get :show, params: { id: ids } }"),
  "test, several write" => TEST.("ids, other = [1], 2\n    get :show, params: { id: ids }"),
  "test, written with ||=" => TEST.("@ids ||= [1]\n    get :show, params: { id: @ids }"),
  "test, sent verb" => TEST.("send(:get, :show, params: { id: [1] })"),
  "test, computed verb" => TEST.("%i[get post].each { |verb| public_send(verb, :show, params: { id: [1] }) }"),
  "test, new request" => TEST.("one = GoodsController.new\n    one.request = ActionDispatch::TestRequest.create\n    one.send(:read_id)"),
  "test, before any request" => TEST.("@controller.send(:read_id)"),
  "test, own routes" => TEST.("with_routing do |set|\n      set.draw { get \"all\" => \"goods#show\" }\n      get :show\n    end"),
  "test of requests, own routes" => { "test/all_test.rb" => "class AllTest < ActionDispatch::IntegrationTest\n  def test_all\n    with_routing do |set|\n      set.draw { get \"all\" => \"goods#show\" }\n      get \"/all\"\n    end\n  end\nend" },
  "test, own class of tests" => { "test/a_test.rb" => "module ActionController\n  class GoodsTest < TestCase\n    def test_a = get(:show, params: { id: [1] })\n  end\nend" }
}.freeze
if $PROGRAM_NAME == __FILE__
  FORMS.each { |name, texts| puts "#{Sigfactory::RequestWrites.places(texts, Set["id"]).empty? ? "through" : "held   "} #{name}" }
end
