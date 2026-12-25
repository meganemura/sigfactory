# frozen_string_literal: true

# A class of a test holds the concern too, whose params no route filled, while the
# controller has the key in each read of its own.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :jars, only: :show\nend\n",
    "app/controllers/concerns/has_jar.rb" => "module HasJar\n  private\n\n  def jar_number\n    @jar = params[:id]\n  end\nend\n",
    "app/controllers/jars_controller.rb" => "class JarsController < ActionController::Base\n  include HasJar\n\n  def show\n    @lid = params[:id]\n    jar_number\n    head(:ok)\n  end\nend\n",
    "test/controllers/jar_test.rb" => "class JarHolder\n  include HasJar\n\n  def params = ActionController::Parameters.new({})\n  def number = jar_number\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a class of a test holds the concern too, whose controller has the key", nil, "nil", "HasJar@jar"]
].freeze
