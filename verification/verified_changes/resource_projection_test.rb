# frozen_string_literal: true

require "minitest/autorun"
require_relative "resource_projection"

class ResourceProjectionTest < Minitest::Test
  Rules = VerifiedChanges::ResourceProjection

  def test_literal_subset
    routes = Rules.routes(<<~RUBY)
      Rails.application.routes.draw do
        raise "never execute the source"
        resources :notes, except: :show do
          scope module: "notes" do
            scope defaults: { user_id: "me" } do
              resource :flag, only: %i[create destroy], module: :tools
            end
          end
        end
        resources dynamic_name
      end
    RUBY
    direct = ActionDispatch::Routing::RouteSet.new
    direct.draw do
      resources :notes, except: :show do
        scope module: "notes" do
          scope defaults: { user_id: "me" } do
            resource :flag, only: %i[create destroy], module: :tools
          end
        end
      end
    end
    signature = ->(set) { set.map { |r| [r.verb, r.defaults, r.required_parts, r.path.spec.to_s] } }
    assert_equal signature.call(direct.routes), signature.call(routes)
    one = Rules.paths(routes, "notes/tools/flags", "create", "note_id")
    default = Rules.paths(routes, "notes/tools/flags", "create", "user_id")
    missing = Rules.paths(routes, "notes", "show", "id")
    assert_equal [:scalar], one
    assert_equal [:other], default
    assert_empty missing
    assert_equal [true, false, false, false], Rules.check_groups([[one], [one, default], [one, missing], []])
  end
end
