# frozen_string_literal: true
# Which text of an app may put another value than the path's String under a
# key of the route. Every place that names the parameters counts but the
# listed reads, so each form here is one the list must not take in, or one
# it must.
require_relative "test_helper"

class RequestWritesTest < Minitest::Test
  WRITES = {
    "a write of the key" => "params[:id] = 1",
    "a write under a name" => "params[key] = 1",
    "a write where there is none" => "params[:id] ||= [1]",
    "a write among others" => "params[:id], other = 1, 2",
    "a merge in place" => "params.merge!(id: 1)",
    "a delete of the key" => "params.delete(:id)",
    "another name for the parameters" => "copy = params\ncopy[:id] = 1",
    "the parameters in parentheses" => "(params)[:id] = 1",
    "permit!, which gives the parameters themselves" => "params.permit!.merge!(id: 1)",
    "each, which gives the parameters themselves" => "params.each { |k, v| k }.store(:id, 1)",
    "a block that is handed them" => "params.tap { |given| given[:id] = 1 }",
    "a block that yields them" => "yield params",
    "the last value of a method" => "def given = params",
    "a method with no body in sight" => "Filler.new(params)",
    "a value of a hash" => "render locals: { given: params }",
    "the parameters of the path" => "request.path_parameters[:id] = 1",
    "a constraint" => "constraints(->(req) { req.path_parameters.store(:id, 1) }) { resources :goods }",
    "a subscriber" => "ActiveSupport::Notifications.subscribe(\"x\") { |event| event.payload[:request].parameters[:id] = 1 }",
    "new parameters" => "controller.params = { id: 1 }",
    "new parameters of the path" => "request.path_parameters = { id: 1 }",
    "new parameters among others" => "self.params, other = {}, 1",
    "Rack's own writer" => "request.update_param(:id, 1)",
    "the header" => "request.env[\"action_dispatch.request.path_parameters\"][:id] = 1",
    "the header in two literals" => "request.env[\"action_dispatch.request\" \".path_parameters\"][:id] = 1",
    "the header with a name in it" => "request.env[\"action_dispatch.request.\#{name}\"][:id] = 1",
    "the header behind an escape" => "request.env[\"action_dispatch.request.p\\x61th_parameters\"][:id] = 1",
    "a send" => "controller.send(:params)[:id] = 1",
    "a method object" => "controller.method(:params).call[:id] = 1",
    "a delegate" => "delegate :params, to: :controller",
    "a second name" => "alias given params",
    "a method of the name" => "def params = { id: 1 }",
    "the variable" => "@_params = { id: 1 }",
    "the variable by its name" => "controller.instance_variable_get(:@_params)[:id] = 1",
    "a template in a string" => "render inline: \"<% params[:id] = 1 %>\"",
    "a template in a string that gives them another name" => "render inline: \"<% kept = params; kept[:id] = 1 %>\"",
    "a template in a string that takes them from the request" => "render inline: \"<% kept = request.parameters\\nkept[:id] = 1 %>\"",
    "code with no sign in a string that is run" => "eval(\"fill params\")",
    "code in a string" => "eval(\"params[:id] = 1\")",
    "a pattern" => "params => given"
  }.freeze

  READS = {
    "a read" => "params[:id]",
    "a write of another key" => "params[:page] = 1\nparams[:sort] ||= \"new\"\nnil",
    "a permit" => "params.require(:good).permit(:name)",
    "a copy" => "link_to(\"x\", goods_path(**params))",
    "a loop that is no last value" => "params.each { |k, v| puts k }\nnil",
    "a merge into another hash" => "defaults.merge(params)",
    "a question" => "if params\n  1\nend",
    "text around them" => "\"got \#{params}\"",
    "a key of the name" => "post goods_path, params: { id: [1] }",
    "the name of a grant" => "\"urn:ietf:params:oauth:grant-type:device_code\"",
    "the name of a test" => "test \"create with default params from x.com\" do\nend",
    "a message" => "raise \"The parameters are wrong.\"",
    "the query" => "request.query_parameters[:id] = 1"
  }.freeze

  # @rbs texts: Hash[String, String]
  def places(texts, strings = []) = Sigfactory::RequestWrites.places(texts, Set["id", "goods_id"], strings.to_set)

  def test_each_other_use_of_the_parameters_counts
    WRITES.each { |name, text| assert_equal %w[id goods_id], places("lib/a.rb" => text).keys, name }
  end

  def test_the_listed_reads_do_not
    READS.each { |name, text| assert_empty places("lib/a.rb" => text), name }
  end

  def test_a_method_that_is_handed_them_is_read_by_its_parameter
    call = "class A\n  def show = Good.find(own(1, params))\n"
    assert_empty places("a.rb" => "#{call}  def own(one, given) = given[:id]\nend")
    assert_empty places("a.rb" => "#{call}  def own(one, given) = other(given)\n  def other(given) = given.fetch(:id)\nend")
    {
      "it writes them" => "  def own(one, given) = given[:id] = 1\n",
      "it hands them on" => "  def own(one, given) = Filler.call(given)\n",
      "it keeps them" => "  def own(one, given) = @given = given\n",
      "a method below writes them" => "  def own(one, given) = other(given)\n  def other(given) = given.clear\n",
      "it takes a rest" => "  def own(*given) = given.last[:id]\n",
      "a block sees its frame" => "  def own(one, given) = run(binding)\n",
      "another def of the name writes them" => "  def own(one, given) = given[:id]\nend\nclass B\n  def own(one, given) = given.clear\n",
      "a text gives the name a body" => "  def own(one, given) = given[:id]\n  define_method(:own) { |one, given| given.clear }\n"
    }.each { |name, body| refute_empty places("a.rb" => "#{call}#{body}end"), name }
  end

  # A controller test hands the path's keys to the action itself.
  def test_a_controller_test_counts_for_the_keys_it_gives_a_list
    head = "class GoodsControllerTest < ActionController::TestCase\n  def test_show\n"
    given = ->(body) { places("test/goods_test.rb" => "#{head}    #{body}\n  end\nend").keys }
    assert_empty given.("get :show, params: { id: 1 }")
    assert_empty given.("get :show, params: { id: goods(:one).id }")
    assert_empty given.("get :show, params: { name: [1] }")
    assert_equal ["id"], given.("get :show, params: { id: [1] }")
    assert_equal ["id"], given.("get :show, params: { id: true }")
    assert_equal ["id"], given.("ids = Good.all.map(&:id)\n    get :show, params: { id: ids, goods_id: 2 }")
    assert_equal %w[id goods_id], given.("get :show, params: given")
    assert_equal %w[id goods_id], given.("get :show, params: { **given }")
    # A test of a whole request puts them into the query.
    assert_empty places("test/goods_test.rb" => "get \"/goods\", params: { id: [1] }")
  end

  def test_a_to_param_of_the_app_may_give_another_value
    tests = { "test/a_test.rb" => "class T < ActionController::TestCase\n  def test_a = get(:show, params: { id: good })\nend" }
    assert_empty places(tests)
    assert_empty places({ **tests, "a.rb" => "class Good\n  def to_param = slug\nend" }, ["slug"])
    assert_equal ["id"], places({ **tests, "a.rb" => "class Good\n  def to_param = slug\nend" }).keys
    assert_equal ["id"], places({ **tests, "a.rb" => "class Good\n  def to_param = id\nend" }).keys
  end
end
