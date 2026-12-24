# frozen_string_literal: true

# A route whose name is a word of Rails, as `delegate` is, names no method that
# may call another one.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :orders, only: :show\n  namespace :shop do\n    resources :delegate, only: :show\n  end\nend\n",
    "app/models/routed_crate.rb" => "class RoutedCrate\n  def put(size) = @size = size\n  def go = weigh(2)\n\n  private\n\n  def weigh(size) = size.to_s\nend\nclass RoutedShelf\n  def go = RoutedCrate.new.put(1)\nend\n"
  }
}.freeze
CASES = [
  ["right, an argument", nil, "1", "RoutedCrate#put(size)"],
  ["right, an argument of a private method", nil, "2", "RoutedCrate#weigh(size)"]
].freeze
