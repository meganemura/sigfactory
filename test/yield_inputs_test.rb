# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/yield_inputs"

class YieldInputsTest < Minitest::Test
  Rule = Sigfactory::YieldInputs
  Results = Sigfactory::Results
  PATH = "app/fetch.rb"

  def scan(body, formals: "value")
    Rule.scan(PATH => "def forward(http, req); http.request(req) { |#{formals}| #{body} }; end")
  end

  def test_only_the_original_binding_can_flow
    assert_equal({ [PATH, 1] => ["forward", 1, "request"] }, scan("yield value if ready?"))
    ["yield nil", "yield value, value", "yield value; yield value", "value = 1; yield value",
     "value ||= 1; yield value", "value, other = a; yield value", "yield value if block_given?",
     "other { |value| yield value }", "eval(code); yield value", "yield value; super"].each do |body|
      assert_empty scan(body), body
    end
    assert_empty scan("yield value", formals: "value, extra")
    assert_empty scan("yield value", formals: "value = 3")
  end

  def test_forwarding_can_invoke_the_outer_block_with_another_value
    ["def f(...); delegate(...);", "def f(&); delegate(&);", "def f(&handler); delegate(&handler);"].each do |prefix|
      assert_empty Rule.scan(PATH => "#{prefix} http.request(req) { |r| yield r }; end")
    end
  end

  def test_a_cached_block_input_round_trips_and_is_withdrawn_at_the_limit
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir, contracts: [])
      input = Results::NONE.with(block_inputs: { "::Forwarder#forward" => "::Net::HTTPResponse" })
      workspace.send(:write_decisions, "experiment", input)
      assert_equal input, workspace.decisions("experiment")
      assert_nil workspace.decisions("other")
      assert_empty workspace.send(:unsettled, Results::NONE, input).block_inputs
      workspace.send(:write_decisions, "control", Results::NONE)
      assert_equal Results::NONE, workspace.decisions("control")
    end
  end

  def test_declaration_receiver_and_site_must_agree
    sites = scan("yield value")
    result = Results::Result.new(path: PATH, line: 1, owner: "::Forwarder", name: "forward",
      singleton: false, body: "untyped", body_text: nil, returns: [])
    call = Sigfactory::Parameters::Call.new(path: PATH, line: 1, name: "request", kind: "typed",
      receiver: "lvar", receiver_type: "::Net::HTTP", reached: ["::Net::HTTP#request"],
      arguments: [], keywords: {}, spread: nil)
    typed = Rule.decide(sites, [result], [call])
    assert_equal({ "::Forwarder#forward" => "::Net::HTTPResponse" }, typed)
    refute Results.settled?(Results::NONE, Results::NONE.with(block_inputs: typed))
    assert_empty Rule.decide(sites, [result], [call, call])
    assert_empty Rule.decide(sites, [result], [call.with(reached: [])])
    assert_empty Rule.decide(sites, [result], [call.with(receiver_type: "::Other")])
    assert_empty Rule.decide(sites, [result, result], [call])
    assert_empty Rule.decide(sites, [result.with(singleton: true)], [call])
  end
end
