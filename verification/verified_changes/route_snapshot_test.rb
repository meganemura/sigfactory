# frozen_string_literal: true

require "minitest/autorun"
require_relative "route_snapshot"

class RouteSnapshotTest < Minitest::Test
  Rules = VerifiedChanges::RouteSnapshot

  def draw(&block)
    set = ActionDispatch::Routing::RouteSet.new
    set.draw(&block)
    set.routes
  end

  def capture(routes, filter = :all)
    Rules.table(routes, "notes", "id", filter, ["show"])
  end

  def test_reuse
    src = capture(Rules.routes("Rails.application.routes.draw do; resources :notes, only: :show; end"))
    same = capture(draw { resources :notes, only: :show })
    extra = draw do
      resources :notes, only: :show
      get "feed", to: "notes#feed"
    end
    alias_path = capture(draw do
      resources :notes, only: :show
      get "preview(/:id)", to: "notes#show"
    end)
    safe_alias = capture(draw do
      resources :notes, only: :show
      get "preview/:id", to: "notes#show"
    end)
    changed = capture(draw { post "notes/:id", to: "notes#show" })
    opaque = capture(draw { get "other", to: ->(_) { [200, {}, []] } })
    assert_nil opaque
    pairs = [same, capture(extra), capture(extra, :only), alias_path, safe_alias, changed, opaque].map { [src, _1] }
    pairs.concat([[alias_path, alias_path], [[], []], [nil, same]])
    assert_equal %i[reusable actions reusable alternatives alternatives alternatives unavailable
                    insufficient insufficient unsupported], Rules.check_pairs(pairs)
    assert_equal %i[reused insufficient reused insufficient renewed renewed unavailable
                    insufficient insufficient renewed], Rules.check_pairs(pairs, recheck: true)
  end
end
