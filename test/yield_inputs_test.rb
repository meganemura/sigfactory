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
    ["super", "super(client, req, &nil)", "super()"].each do |body|
      assert_empty lookup.call(source + "\ndef relay(client, req); #{body}; end")
    end
    assert_equal lookup.call(source), lookup.call(source + "\ndef other; super; end")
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

  def test_block_and_parameter_premises_survive_rendering_and_disappear_on_withdrawal
    decision = Sigfactory::Parameters::Decision.new(owner: "::ShippingQuote", method: "initialize",
      parameter: "parcel", type: "::String", reason: nil)
    active = Results::NONE.with(block_inputs: { "::ShippingQuote#rate" => "::Net::HTTPResponse" },
                                parameters: [decision])
    writer = Sigfactory::Signatures::Writer.new(Shop.facts, Shop.declarations, Shop.outlines)
    source = writer.files_for(active).fetch("shipping_quote.rbs")
    assert_includes source, "%a{hypothesis: H_yield} private def rate:"
    assert_includes source, "%a{hypothesis: H_yield} def initialize: (::String parcel"
    assert_equal 2, source.scan("H_yield").size
    RBS::Parser.parse_signature(source)
    assert_equal source, Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, [], active).fetch("shipping_quote.rbs")
    refute_includes writer.files_for(Results::NONE).fetch("shipping_quote.rbs"), "H_yield"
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

  def test_a_lost_input_restarts_with_the_relay_disabled
    Dir.mktmpdir do |root|
      Probe.write(root, "reader.gemspec", 'Gem::Specification.new { |s| s.name = "reader" }')
      Probe.write(root, "lib/reader.rb", <<~SOURCE)
        class Reader
          def size = 3
          private
          def forward(http, req)
            http.request(req) { |value| yield value }
          end
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      previous = ENV["SIGFACTORY_YIELD_INPUT"]
      original = Rule.method(:decide)
      ENV["SIGFACTORY_YIELD_INPUT"] = "1"
      # Shop forks. Simulate a one-round withdrawal and a caller that
      # returns if the inference engine allows another relay attempt.
      round = 0
      Rule.define_singleton_method(:decide) do |sites, *|
        round += 1
        warn "relay-round #{round} candidates #{sites.size}"
        sites.empty? || round == 2 ? {} : { "::Reader#forward" => "::String" }
      end
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      assert_includes err, "relay-round 2 candidates 1"
      assert_includes err, "relay-round 3 candidates 0"
      written = Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sum("") { File.read(_1) }
      assert_match(/def size: .*-> ::Integer$/, written)
      refute_includes written, "{ (::String) -> untyped }"
    ensure
      Rule.define_singleton_method(:decide, original) if original
      ENV["SIGFACTORY_YIELD_INPUT"] = previous
    end
  end

  def test_withdrawal_includes_partial_loss_and_replacement_even_at_equal_size
    one = Results::NONE.with(block_inputs: { "C#f" => "String" })
    two = Results::NONE.with(block_inputs: one.block_inputs.merge("C#g" => "Integer"))
    refute Rule.withdrawn?(Results::NONE, one)
    refute Rule.withdrawn?(one, one)
    refute Rule.withdrawn?(one, two)
    assert Rule.withdrawn?(two, one)
    assert Rule.withdrawn?(one, Results::NONE)
    assert Rule.withdrawn?(one, Results::NONE.with(block_inputs: { "C#f" => "Symbol" }))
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
