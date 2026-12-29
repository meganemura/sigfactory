# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_path"

class QueryPathTest < Minitest::Test
  def members(source)
    Chain::QueryPath.members(Prism.parse("Shop.routes.draw do; #{source}; end").value)
  end

  def test_member_path
    assert_equal({ ["::ItemsController", "show"] => :standard },
                 members("resources :items, only: [:show, :index]"))
    assert_equal({ ["::ItemsController", "sell"] => :custom },
                 members("scope format: 'html' do; resources :items, only: [:index] do; member do; post :sell; end; end; end"))
    assert_empty members("resources :items, only: [:show], param: :sku")
    assert_empty members("resources :items, only: [:show], **opts")
    assert_empty members("resources :items, only: [:index] do; collection do; post :sell; end; end")
    assert_empty members("scope module: :admin do; resources :items, only: [:show]; end")
  end
end
