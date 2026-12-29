# frozen_string_literal: true

require "minitest/autorun"
require_relative "through_roots"

class ThroughRootsTest < Minitest::Test
  def test_recorded_dispatch
    info = ["/gems/active_support/current_attributes.rb", 1, "shop"]
    modules = { "Context" => { "objects" => ["Context", "ActiveSupport::CurrentAttributes"],
                              "itself" => ["<Context>"], "own" => { "shop" => info },
                              "methods" => { "shop" => info } } }
    expr = Prism.parse("Context.shop").value.statements.body.first
    assert_equal ["Context", :shop], Chain::ThroughRoots.generated(expr, modules)
    modules["Context"]["methods"]["shop"] = ["/app/context.rb", 1, "shop"]
    assert_nil Chain::ThroughRoots.generated(expr, modules)
  end

  def test_intersection
    modules = %w[Shop Branch Other].to_h do |name|
      [name, { "class" => true, "objects" => [name], "methods" => { "items" => 0, "sales" => 0 } }]
    end
    modules["Branch"]["methods"]["items"] = nil
    modules["Other"]["methods"].delete("sales")
    assert_equal %w[Shop Other], Chain::ThroughRoots.candidates(["items"], modules)
    assert_equal %w[Shop Branch], Chain::ThroughRoots.candidates(["sales"], modules)
    assert_equal ["Shop"], Chain::ThroughRoots.candidates(%w[items sales], modules)
  end
end
