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

  def test_required_blocks_need_a_witness_and_no_blockless_calls
    wrapper = "def relay(http, req); http.request(req) { |r| yield r if ready? }; end"
    sites = Rule.scan(PATH => wrapper)
    lookup = ->(text) { Rule.block_sites({ PATH => text }, sites) }
    assert_empty lookup.call(wrapper)
    source = "relay(client, req) { |r| consume(r) }"
    assert_equal Set[[PATH, 1, "relay"]], lookup.call(source)
    ["relay(client, req)", "self.relay(client, req)", "relay(client, req, &maybe)",
     "send(:relay, client, req)", "method(:relay)", "alias copy relay"].each do |other|
      assert_empty lookup.call(source + "; " + other), other
    end
    assert_empty lookup.call("def")
    assert_equal lookup.call(source), lookup.call(source + "\nother.relay(client)")
    ["relay(client, req)", "relay(*args)", "relay(client, req, &maybe)"].each do |other|
      assert_empty lookup.call(source + "\n" + other)
    end
  end

  def test_only_the_original_binding_can_flow
    assert_equal({ [PATH, 1] => ["forward", 1, "request", 2] }, scan("yield value if ready?"))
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

  def test_a_relay_that_disappeared_earlier_cannot_leave_a_stale_parameter_at_the_limit
    decision = Sigfactory::Parameters::Decision.new(owner: "::Client", method: "consume",
      parameter: "value", type: "::Net::HTTPResponse", reason: nil)
    after = Results::NONE.with(parameters: [decision])
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir, contracts: [])
      assert_equal after, workspace.send(:unsettled, after, after)
      limited = workspace.send(:unsettled, after, after, relay_used: true)
      assert_nil limited.parameters.first.type
      assert_match(/block input/, limited.parameters.first.reason)
      assert_empty limited.block_inputs
    end
  end

  def test_declaration_receiver_and_site_must_agree
    sites = scan("yield value")
    result = Results::Result.new(path: PATH, line: 1, owner: "::Forwarder", name: "forward",
      singleton: false, body: "untyped", body_text: nil, returns: [])
    call = Sigfactory::Parameters::Call.new(path: PATH, line: 1, name: "request", kind: "typed",
      receiver: "lvar", receiver_type: "::Net::HTTP", reached: ["::Net::HTTP#request"],
      arguments: [], keywords: {}, spread: nil)
    caller = call.with(name: "forward", line: 8, reached: ["::Forwarder#forward"])
    blocks = Set[[PATH, 8, "forward"]]
    typed = Rule.decide(sites, [result], [call, caller], blocks)
    assert_equal({ "::Forwarder#forward" => "::Net::HTTPResponse" }, typed)
    refute Results.settled?(Results::NONE, Results::NONE.with(block_inputs: typed))
    both = blocks | [[PATH, 9, "forward"]]
    second = caller.with(line: 9)
    assert_equal typed, Rule.decide(sites, [result], [call, caller, second], both)
    assert_empty Rule.decide(sites, [result], [call, caller], both)
    [second.with(kind: "error", reached: []), second.with(reached: []), second.with(reached: ["::Other#forward"])].each do |lost|
      assert_empty Rule.decide(sites, [result], [call, caller, lost], both)
    end
    assert_empty Rule.decide(sites, [result], [call.with(kind: "error"), caller], blocks)
    other = caller.with(line: 9, reached: ["::Other#forward"])
    assert_equal typed, Rule.decide(sites, [result], [call, caller, other], blocks)
    [[call], [call, caller, caller.with(line: 9)], [call, caller, caller],
     [call, caller.with(reached: caller.reached + other.reached)], [call, caller.with(kind: "error")],
     [call, call, caller], [call.with(reached: []), caller], [call.with(receiver_type: "::Other"), caller]].each do |calls|
      assert_empty Rule.decide(sites, [result], calls, blocks)
    end
    assert_empty Rule.decide(sites, [result, result], [call, caller], blocks)
    assert_empty Rule.decide(sites, [result.with(singleton: true)], [call, caller], blocks)
  end
end
