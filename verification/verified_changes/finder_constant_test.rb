# frozen_string_literal: true

require "minitest/autorun"
require_relative "finder_constant"

class LookupParent < ActionController::Base
  Item = Class.new
end

module FinderSpace
  Item = Class.new do
    def self.find(id)
      "outer-#{id}"
    end
  end

  class SamplesController < LookupParent
    NEST = Module.nesting
    before_action :load_item
    def show
      render plain: @item
    end

    private

    def load_item
      @item = Item.find(params[:id])
    end
  end
end

class FinderSpace::Compact < LookupParent
  NEST = Module.nesting
  def selected = Item
end

class FinderConstantTest < Minitest::Test
  Rules = VerifiedChanges::FinderConstant

  def test_nesting_and_shadow
    controller = FinderSpace::SamplesController
    routes = ActionDispatch::Routing::RouteSet.new
    routes.draw { get "items/:id", to: "finder_space/samples#show" }
    node = Prism.parse("def load_item; @item = Item.find(params[:id]); end").value.statements.body.first
    assert_equal "outer-3", routes.call(Rack::MockRequest.env_for("/items/3")).last.each.to_a.join
    sample = Rules.bind(controller, routes.routes, node, nesting: controller::NEST, model: FinderSpace::Item)
    assert_equal [:renewed], Rules.check_samples([sample])
    refute Rules.matches?(controller, controller::NEST, [:Item], LookupParent::Item)
    controller.const_set(:Item, Class.new { def self.find(id) = "inner-#{id}" })
    assert_equal "inner-3", routes.call(Rack::MockRequest.env_for("/items/3")).last.each.to_a.join
    refute Rules.matches?(controller, controller::NEST, [:Item], FinderSpace::Item)
  ensure
    controller.send(:remove_const, :Item) if controller.const_defined?(:Item, false)
  end

  def test_compact_definition_and_qualified
    c = FinderSpace::Compact
    assert_same LookupParent::Item, c.new.selected
    assert Rules.matches?(c, c::NEST, [:Item], LookupParent::Item)
    assert Rules.matches?(c, c::NEST, %i[FinderSpace Item], FinderSpace::Item)
    refute Rules.matches?(c, c::NEST, %i[LookupParent Item], FinderSpace::Item)
  end

  def test_unknowns
    c = Class.new(LookupParent)
    c.autoload(:Item, "never_load_this_file")
    refute Rules.matches?(c, [c], [:Item], LookupParent::Item)
    refute Rules.matches?(c, [], [:Item], LookupParent::Item)
  end
end
