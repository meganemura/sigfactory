# frozen_string_literal: true

# `index` has no :id in its path, and reads `params[:id]` where no reach of
# the controller's own defs leads: in a module that this one controller
# includes, from app/ or lib/, in a block of the class body, and in a def
# that params is handed to. `show`, whose path has one, reads it as a String.
form = lambda do |name, head, index, concern = nil|
  { "app/controllers/#{name}s_controller.rb" => <<~RUBY, **(concern || {}) }
    class #{name.capitalize}sController < ActionController::Base
      #{head}

      def index
        #{index}
        head :ok
      end

      def show
        own
        head :ok
      end

      private

      def own = params[:id]
      def keep(given) = given
      def take(given) = given[:id]
    end
  RUBY
end
mod = ->(name) { "module Has#{name.capitalize}\n  def find_#{name} = params[:id]\nend\n" }

SHOP = {
  "write" => {
    **form.call("plain", "include HasPlain", "find_plain", "app/controllers/concerns/has_plain.rb" => mod["plain"]),
    **form.call("shelf", "include HasShelf", "find_shelf", "lib/has_shelf.rb" => mod["shelf"], "config/initializers/has_shelf.rb" => "require Rails.root.join(\"lib/has_shelf\").to_s\n"),
    **form.call("block", "before_action { keep(params[:id]) }", ""),
    **form.call("hand", "", "take(params)"),
    "app/controllers/concerns/has_right.rb" => mod["right"],
    "app/controllers/rights_controller.rb" => "class RightsController < ActionController::Base\n  include HasRight\n\n  def show\n    find_right\n    head :ok\n  end\nend\n",
    "config/routes.rb" => <<~'RUBY'
      Rails.application.routes.draw do
        resources :plains, :shelfs, :blocks, :hands, only: %i[index show]
        resources :rights, only: :show
      end
    RUBY
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["a module of one controller", nil, "nil", "HasPlain#find_plain"],
  ["a module of one controller, under lib/", nil, "nil", "HasShelf#find_shelf"],
  ["a block of the class body", nil, "nil", "BlocksController#keep"],
  ["params handed to a def", nil, "nil", "HandsController#take"],
  ["the def of the controller", nil, "\"4\"", "PlainsController#own"],
  ["a module whose controller has the key everywhere", nil, "\"4\"", "HasRight#find_right"]
].freeze
