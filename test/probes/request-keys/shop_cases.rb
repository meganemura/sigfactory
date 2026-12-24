# frozen_string_literal: true

# A controller reads a key of the request whose name is a mixer's, which
# mixes nothing in.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/keyed_crate.rb" => "class KeyedCrate\n  def title = \"a\"\nend\n",
    "app/controllers/keyed_controller.rb" => "class KeyedController < ActionController::Base\n  def index\n    @whole = params[:include].to_s.include?(\"lines\")\n    head :ok\n  end\nend\n"
  }
}.freeze
CASES = [["beside a controller that reads the key", nil, "\"a\"", "KeyedCrate#title"]].freeze
