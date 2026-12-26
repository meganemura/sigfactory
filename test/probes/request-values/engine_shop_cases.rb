# frozen_string_literal: true

# An object of the app's own that is called params holds what the app gives it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/models/teller.rb" => "class Teller\n  def params = { item: :odd }\n  def go = Kept.new(params[:item]).told\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a params that is no request's", nil, ":odd", "Kept#initialize(item)"]].freeze
