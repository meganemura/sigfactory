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

  # A controller test hands the path's keys to the action itself, so each
  # value there has to be shown to end as one String.
  def test_a_controller_test_counts_for_the_keys_it_gives_no_text
    texts = lambda do |body, beside = ""|
      { "test/goods_test.rb" => "class GoodsControllerTest < ActionController::TestCase\n#{beside}  def test_show\n    #{body}\n  end\nend\n" }
    end
    given = ->(*parts) { places(texts.(*parts), ["slug"]).keys }
    ["1", "goods(:one).id", ":new", "\"a-\#{name}\"", "Good.first.slug", "[1, 2].join(\"-\")"].each do |value|
      assert_empty given.("get :show, params: { id: #{value} }"), value
      assert_empty given.("one = #{value}\n    get :show, params: { id: one }"), value
      assert_empty given.("@one ||= #{value}\n    get :show, params: { id: @one }"), value
    end
    ["[1]", "true", "nil", "good", "goods(:one, :two)", "Good.first(2)", "\"1 2\".scan(/\\d/)", "Array(1)", "1 == 1", "rows[:ids]", "Good.first&.id",
     "one ? 1 : [2]", "Good.pluck(:slug)"].each do |value|
      assert_equal ["id"], given.("get :show, params: { id: #{value} }"), value
      assert_equal ["id"], given.("send(:get, :show, params: { id: #{value} })"), value
      assert_equal ["id"], given.("public_send(verb, :show, params: { id: #{value} })"), value
    end
    assert_empty given.("get :show, params: { name: [1] }")
    assert_empty given.("one = 1\n    get :show, params: { id: one }", "  let(:one) { 2 }\n")
    assert_equal ["id"], given.("one = 1\n    get :show, params: { id: one }", "  let(:one) { [2] }\n")
    assert_equal ["id"], given.("ask([1])", "  def ask(id) = get(:show, params: { id: id })\n")
    assert_equal ["id"], given.("[[1]].each { |one| get :show, params: { id: one } }")
    assert_equal ["id"], given.("one, other = [1], 2\n    get :show, params: { id: one }")
    assert_equal ["id"], given.("get :show, params: { id: one }", "  def one\n    return [1] if @many\n    1\n  end\n")
    ["get :show, params: given", "get :show, params: { **given }", "get(:show, **given)", "get(*given)", "method(:get).call(:show, params: { id: [1] })",
     "@controller.send(:read_id)", "subject.send(:read_id)", "controller.read_id", "read(@controller)"].each do |text|
      assert_equal %w[id goods_id], places("spec/controllers/goods_spec.rb" => text).keys, text
    end
    assert_empty places("spec/controllers/goods_spec.rb" => "get :show\n@controller.view_assigns[\"goods\"]\nallow(controller).to receive(:sign_in)")
    # A test of a whole request puts them into the query.
    assert_empty places("test/goods_test.rb" => "get \"/goods\", params: { id: [1] }\nput upload_path, params: given")
    assert_empty places("test/goods_test.rb" => "path = one\nput path, params: given")
  end

  def test_a_column_that_the_app_reads_another_way_gives_what_its_def_gives
    test = "class T < ActionController::TestCase\n  def test_a = get(:show, params: { id: good(1).slug })\nend"
    given = ->(body) { places({ "test/a_test.rb" => test, "app/models/good.rb" => "class Good\n  def slug = #{body}\nend" }, ["slug"]).keys }
    assert_empty given.("name.parameterize")
    assert_empty given.("\"a\"")
    assert_equal ["id"], given.("names")
    assert_equal ["id"], given.("(return [1]; \"a\")")
  end

  # What gives a read another request, or runs it with no route.
  ELSEWHERE = {
    "a stub of the parameters" => "controller.stubs(params: { id: 1 })",
    "a stub of the parameters, by RSpec" => "allow(controller).to receive_messages(params: given)",
    "a stub of the request" => "@controller.stubs(:request).returns(other)",
    "a stub of the request, by RSpec" => "allow_any_instance_of(GoodsController).to receive(:request).and_return(other)",
    "a stub of the request, by its key" => "allow(controller).to receive_messages(request: other)",
    "another reader of the request" => "def request = OTHER",
    "another reader of the request, by its name" => "define_method(:request) { OTHER }",
    "another reader of the request, by an alias" => "alias request other",
    "another request" => "controller.request = other",
    "another request, by its other name" => "controller.set_request!(other)",
    "another request, by a name" => "controller.public_send(:request=, other)",
    "the variable of the request" => "controller.instance_variable_set(:@_request, other)",
    "the variable, written there" => "@_request = other",
    "the request made again" => "request.send(:initialize, env)",
    "the env put in place" => "request.env.replace(other)",
    "the env handed on" => "fill(request.env)",
    "the env kept" => "kept = one.env",
    "the env by a name" => "request.public_send(:env)[key] = 1",
    "the env of a middleware" => "def call(env) = env.merge!(other)",
    "the header's constant" => "env[ActionDispatch::Http::Parameters::PARAMETERS_KEY] = one",
    "an action by its name" => "one.action(:show).call(env)",
    "an action dispatched" => "GoodsController.dispatch(:show, request, response)",
    "an action processed" => "one.process(:show)",
    "a controller made" => "GoodsController.new.show",
    "routes added" => "Rails.application.routes.append { get \"all\" => \"goods#show\" }",
    "routes drawn on a set" => "set.draw { get \"all\" => \"goods#show\" }",
    "routes of a test" => "with_routing { |set| get \"/all\" }",
    "the class of the parameters, opened" => "class ActionController::Parameters\n  def [](key) = 1\nend",
    "the class, opened in its module" => "module ActionController\n  class Parameters\n    def [](key) = 1\n  end\nend",
    "the class, refined" => "refine(ActionController::Parameters) { def [](key) = 1 }",
    "the class, given a module" => "ActionController::Parameters.prepend(Odd)",
    "the class, handed on" => "Odd.open(ActionController::Parameters)",
    "the Hash behind them, opened" => "class ActiveSupport::HashWithIndifferentAccess\n  def [](key) = 1\nend",
    "the Hash behind them, by a list" => "[ActiveSupport::HashWithIndifferentAccess].each { |one| one.class_eval { def [](key) = 1 } }",
    "a template of its own" => "ActionView::Template.new(source, \"page\", handler, locals: [])",
    "a resolver of its own" => "class TextResolver < ActionView::Resolver\nend",
    "the module of the templates, opened" => "module ActionView\n  class TextResolver < Resolver\n  end\nend",
    "a template that a value gives" => "render inline: source",
    "a template that a value gives, by an option" => "options[:inline] = source",
    "a text that is run" => "eval(source)",
    "a text that is run as a template" => "ERB.new(source).result(binding)"
  }.freeze
  BESIDE = {
    "a method that sends a request" => "def request(url) = Net::HTTP.get(url)",
    "a stub of a client" => "client.expects(:request).returns(one)",
    "the request of the current user" => "attribute :session, :request\ndelegate :host, to: :request",
    "a class that keeps the request" => "Current.request = request",
    "one header of the env" => "request.env[\"HTTP_USER_AGENT\"].to_s",
    "one header of the env, written" => "request.env[\"devise.mapping\"] = 1",
    "the environment of Rails" => "Rails.env.replace(\"a\")",
    "an environment of a class" => "@tasks = Tasks\nkept = @tasks.env",
    "a tag of Turbo" => "turbo_stream.action(:replace, one)",
    "the parsers" => "ActionDispatch::Http::Parameters::DEFAULT_PARSERS = {}.freeze",
    "a question for the class" => "one.is_a?(ActionController::Parameters)",
    "new parameters" => "ActionController::Parameters.new(name: 1)",
    "the classes of a column" => "config.active_record.yaml_column_permitted_classes = [ActiveSupport::HashWithIndifferentAccess]",
    "an error of a template" => "rescue_from ActionView::Template::Error, with: :odd",
    "a file sent" => "send_file path, disposition: :inline",
    "a setting of a controller" => "ApplicationController.new.cache_store",
    "a text that is written there" => "render inline: \"<b>a</b>\"",
    "a block that is run" => "one.instance_eval { name }"
  }.freeze

  def test_each_way_to_another_request_counts
    ELSEWHERE.each { |name, text| assert_equal %w[id goods_id], places("lib/a.rb" => text).keys, name }
  end

  def test_what_stands_beside_them_does_not
    BESIDE.each { |name, text| assert_empty places("lib/a.rb" => text), name }
    draw = "Rails.application.routes.draw do\n  get \"all\" => \"goods#show\"\nend"
    assert_empty places("config/routes.rb" => draw)
    refute_empty places("lib/a.rb" => draw)
    refute_empty places("config/initializers/a.rb" => "LATER = -> { Rails.application.routes.append { get \"all\" => \"goods#show\" } }")
  end

  # A def is no answer where another text may give its name another body.
  def test_a_name_that_a_text_spells
    call = "class A\n  def show = Good.find(own(params))\n  def own(given) = given[:id]\nend"
    ["alias own fill", "%i[own].each { |name| define_method(name) { |given| given.clear } }", "%w[own].each { |name| define_method(name) { |given| given.clear } }"].each do |text|
      refute_empty places("a.rb" => call, "b.rb" => text), text
    end
    assert_empty places("a.rb" => call, "b.rb" => "{ own: 1 }")
  end

  def test_a_template_of_another_language
    ["- params.permit!.merge!(id: 1)", "- params[:id], other = 1, 2", "- (other, params[:id]) = 1, 2"].each do |text|
      refute_empty places("app/views/a.html.haml" => text), text
    end
    ["= params[:id]", "%a{ href: params[:id], class: \"a\" }", "= link_to params[:id], class: name == \"a\""].each do |text|
      assert_empty places("app/views/a.html.haml" => text), text
    end
  end
end
