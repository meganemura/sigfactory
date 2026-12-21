# frozen_string_literal: true

require_relative "../../test/test_helper"
require_relative "selection"

class RenderProjectionTest < Minitest::Test
  include VerifiedGeneration

  def writer(overlap: false)
    owners = %w[LocalController EngineController]
    rows = owners.map { |name| {"controller" => name, "templates" => "bot", "partials" => "bot"} }
    members = owners.map do |owner|
      C::Member.new(owner:, name: "render", gem: "paper", path: "paper.rb", shape: "()", type: "() -> ::String",
        defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil, answered_by: "BaseController")
    end
    answers = members.map do |m|
      F::TypedMethod.new(owner: m.owner, name: m.name, state: "defined", gem: m.gem, path: m.path,
        defined_as: "def", defined_by: nil, reads: nil, ahead: [])
    end
    contract = C::Contract.new(name: "paper", premises: [], typed: members, guards: [], assumed: [])
    expansions = {"controller_renders" => rows}
    if overlap
      expansions["route_parameters"] = [{"controller" => "EngineController", "names" => ":id",
                                         "parameters" => "Sigfactory::RouteParameters::EngineController"}]
    end
    facts = Shop.facts.with(typed_methods: answers, expansions:)
    Observed.new(facts, Shop.declarations, Sigfactory::Outline.of("class LocalController; end"), [contract])
  end

  def test_controller_output
    [false, true].each do |overlap|
      observed = writer(overlap:)
      assert_equal [["LocalController", "render"]], observed.result.keys
      assert_equal ["LocalController#render"], compare(observed).fetch(:verified)
    end
  end
end
