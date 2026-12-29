# frozen_string_literal: true

require "minitest/autorun"
require_relative "scope_ranking"

class ScopeRankingTest < Minitest::Test
  def test_shared_source_and_unrecognized_collection
    m = ScopeRanking.new(<<~RUBY)
      class User < ApplicationRecord
        def deactivate
          true
        end
      end
      module Scoped
        def load
          @user = User.active.find(input)
        end
      end
      class Shop
        include Scoped
        def run
          @user.deactivate
          nil
        end
      end
      class Store < Shop
        def show
          @user.deactivate
          nil
        end
      end
    RUBY
    c = Hash.new(0)
    m.measure(c)
    assert_equal 2, c[:gain]
    assert_equal 1, c[:source_count]
    assert_nil m.scoped(Prism.parse("items.each.find(x)").value.statements.body.first)
  end
end
