# frozen_string_literal: true

# params goes on to a method of the app that reads the key under another name,
# where `index` runs, whose path lacks the key, and a file outside app/ holds
# a method that reads it there. The controller's own `show` has the key.
# `KeysController` hands nothing on, so its read stays a String.
READ = "\n  def show\n    @own = params[:id]\n    head :ok\n  end\nend\n"
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :hands, :selves, :shelves, :folders, only: %i[index show]\n  resources :keys, only: :show\nend\n",
    "app/controllers/hands_controller.rb" => "class HandsController < ActionController::Base\n  def index = take(params)\n  def take(given) = @taken = given[:id]\n#{READ}",
    "app/controllers/selves_controller.rb" => "class SelvesController < ActionController::Base\n  def index = take(params.itself)\n  def take(given) = @taken = given[:id]\n#{READ}",
    "lib/has_shelf.rb" => "module HasShelf\n  def index = @taken = params[:id]\nend\n",
    "app/controllers/shelves_controller.rb" => "class ShelvesController < ActionController::Base\n  include HasShelf\n#{READ}",
    "config/initializers/has_folder.rb" => "require Rails.root.join(\"lib/has_shelf\").to_s\n\nmodule HasFolder\n  def index = @taken = params[:id]\nend\n",
    "app/controllers/folders_controller.rb" => "class FoldersController < ActionController::Base\n  include HasFolder\n#{READ}",
    "app/controllers/keys_controller.rb" => "class KeysController < ActionController::Base\n#{READ}"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["params goes to a method of the controller", nil, "nil", "HandsController@taken"],
  ["itself of params goes to a method of the controller", nil, "nil", "SelvesController@taken"],
  ["a module under lib/ reads the key", nil, "nil", "HasShelf@taken"],
  ["a module of an initializer reads the key", nil, "nil", "HasFolder@taken"],
  ["the control, which hands nothing on", nil, "\"1\"", "KeysController@own"]
].freeze
