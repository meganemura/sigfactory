# frozen_string_literal: true

require "minitest/autorun"
require_relative "response"

class ResponseTest < Minitest::Test
  def plan(text, locals: false)
    source = "test 'shop' do\n#{text}\nend\n"
    calls = ResponseRoute.nodes(Prism.parse(source).value).grep(Prism::CallNode).map do |call|
      line, column, name = ResponseRoute.key(call)
      { "kind" => "typed", "receiver_type" => "self", "method_name" => name,
        "start" => { "line" => line, "column" => column },
        "method_decls" => ["#{ResponseRoute::RUNNER}##{name}"] }
    end
    yield calls if block_given?
    file = { "status" => "typed", "calls" => calls }
    ResponseRoute.edit(source, ResponseRoute.routes(source, file, locals: locals))
  end

  def test_local_assignment
    source = "get '/shop'\nbody = response.body\nresponse.status"
    refute_includes plan(source), "shopresp"
    assert_equal 2, plan(source, locals: true).scan("shopresp").size
    ["value = reset!", "value = (x = response.body)", "value = get('/') if ready",
     "value = later { response.body }"].each do |stmt|
      refute_includes plan("get '/'\n#{stmt}\nresponse.status", locals: true), "shopresp"
    end
  end

  def test_linear
    source = plan("get '/shop'\nassert_response :success\nassert shop == response.body")
    assert_includes source, "shopresp.body"
  end

  def test_barriers
    ["reset!", "remove!", "reset! if bad", "get('/shop') if enabled",
     "open_session { |s| s.get '/' }", "value = reset!", "public_send(:reset!)",
     "instance_variable_set(:@response, nil)", "if enabled; get '/'; end"].each do |barrier|
      refute_includes plan("get '/'\n#{barrier}\nresponse.body"), "shopresp", barrier
    end
    refute_includes plan("get '/' if enabled\nresponse.body"), "shopresp"
    refute_includes plan("get '/'\nresponse.body") { _1.clear }, "shopresp"
    refute_includes plan("response.body\nget '/'"), "shopresp"
  end
end

require_relative "response_lookup"
require_relative "response_probe"

class ResponseLookupTest < Minitest::Test
  def test_inherited_definition_requires_full_chain
    source = "/gems/rails-439aad5ac9b0/actionpack/lib/shop.rb"
    mods = { "Shop" => { "objects" => %w[Shop Base] },
             "Base" => { "methods" => { "title" => [source, 2, "title"] } } }
    match = -> { ResponseLookup.matches?(mods, "Shop", "title", "Base", "shop", 2) }
    refute match.call
    mods["Shop"]["methods"] = {}
    assert match.call
    mods["Shop"]["methods"]["title"] = nil
    refute match.call
  end

  def test_probe_leaves_unmatched_reader_and_columns_alone
    source = "response.body\nshopresp.body\nshopresp&.body\n"
    text, picks = ResponseProbe.edit(source)
    assert_equal "response.body\nshopresp.zzzz\nshopresp&.body\n", text
    assert_equal [[2, 9, "zzzz"]], picks
  end
end
