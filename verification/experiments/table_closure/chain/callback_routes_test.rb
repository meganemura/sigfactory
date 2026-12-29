# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_routes"

class CallbackRoutesTest < Minitest::Test
  def coverage(filter, route, arg = "params[:id]")
    tree = Prism.parse(<<~RUBY).value
      class Admin::ItemsController
        before_action :load, #{filter}
        def load
          @item = Item.find(#{arg})
        end
      end
    RUBY
    routes = Prism.parse("Shop.routes.draw do; scope module: 'admin' do; #{route}; end; end").value
    scan = Chain::CallbackRoutes.new
    scan.scan(tree)
    scan.coverage(tree, routes)
  end

  def test_all_actions_need_evidence
    filter = "only: %i[show edit]"
    route = "resources :items, except: :show"
    assert_equal({ groups: { [:id, :incomplete] => 1 }, matches: 1 }, coverage(filter, route))
    assert_equal({ groups: { [:id, :matched] => 1 }, matches: 2 },
                 coverage(filter, route + "; get '/:id/:slug', to: 'items#show'"))
    assert_equal 0, coverage(filter, "resources :items, param: :slug")[:matches]
    assert_equal 0, coverage("only: actions", route)[:matches]
    assert_equal({ [:fallback, :matched] => 1 },
                 coverage("only: :edit", route, "params[:item_id] || params[:id]")[:groups])
  end

  def test_concern_registration
    tree = Prism.parse("module Shop; included do; before_action :load, :check, only: :show; end; end").value
    assert_equal [[:included, ["show"]]], Chain::QueryCallback.registrations(tree)[["::Shop", "check"]]
  end
end
