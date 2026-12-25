# frozen_string_literal: true

# A controller test hands the key of the path what a method of a record gives,
# which is a column that holds a String.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :parcels, only: :show\nend\n",
    "app/controllers/parcels_controller.rb" => "class ParcelsController < ActionController::Base\n  def show = @seen = read_id\n\n  private\n\n  def read_id = params[:id]\nend\n",
    "test/fixtures/line_items.yml" => "one:\n  sku: A1\n",
    "test/controllers/parcels_controller_test.rb" => "class ParcelsControllerTest < ActionController::TestCase\n  test(\"one\") { get :show, params: { id: line_items(:one).slug } }\nend\n"
  },
  "insert" => [
    ["app/models/line_item.rb", "  # What runs before the row", "  def slug = sku\n\n"],
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [["a String column behind a method of the model", nil, "\"A1\"", "ParcelsController#read_id"]].freeze
