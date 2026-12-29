# frozen_string_literal: true

require "minitest/autorun"
require_relative "helper_mapping"

class HelperMappingTest < Minitest::Test
  def setup
    @source = ["/gem/devise/controllers/helpers.rb", 1, "current_shop"]
    @modules = {
      "Shop" => { "class" => true, "objects" => %w[Shop Devise::Models::Authenticatable ActiveRecord::Base] },
      Chain::HelperMapping::OWNER => { "methods" => { "current_shop" => @source } }
    }
  end

  def proposals(body)
    tree = Prism.parse("Shop.routes.draw do; #{body}; end").value
    Chain::HelperMapping.proposals(tree, @modules)
  end

  def test_mapping_without_store_evidence
    assert_equal [[[Chain::HelperMapping::OWNER, :current_shop], "::Shop"]], proposals("devise_for :shops")
    assert_empty proposals("devise_for :shops, class_name: 'Other'")
    assert_empty proposals("devise_for :shops, **options")
    assert_empty proposals("devise_for :shops; devise_for :others")
    assert_empty proposals("namespace :admin do; devise_for :shops; end")
    @source[0] = "/app/helper.rb"
    assert_empty proposals("devise_for :shops")
  end
end
