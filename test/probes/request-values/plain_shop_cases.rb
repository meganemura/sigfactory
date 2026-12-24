# frozen_string_literal: true

# What an initializer is handed where a controller reads the parameters of a
# request: each value is what Action Pack 8.1 gives for a query, a form, a
# JSON body, or a file. Nothing here writes them, so each parameter has the
# classes of the contract request_values.
# [name, nil, run-time value, target]
ALONE = %w[Text Whole Part Yes Nothing Several Nested File].freeze
SHOP = {
  "write" => ALONE.to_h { |name| ["app/models/held_#{name.downcase}.rb", "class Held#{name.downcase}\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"] }.merge(
    "app/models/heldinner.rb" => "class Heldinner\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/models/heldnamed.rb" => "class Heldnamed\n  def initialize(item:) = @item = item\n  def told = @item.to_s\nend\n",
    "app/models/heldboth.rb" => "class Heldboth\n  def self.usual = new(:usual)\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => <<~RUBY
      class CratesController < ActionController::Base
        def show
          @told = [#{ALONE.map { "Held#{_1.downcase}.new(params[:#{_1.downcase}]).told" }.join(", ")}]
          @inner = Heldinner.new(params[:crate][:inner]).told
          @named = Heldnamed.new(item: params[:named].presence).told
          @both = Heldboth.new(params[:both]).told
        end
      end
    RUBY
  ),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a value of a query", nil, "\"a\"", "Heldtext#initialize(item)"],
  ["a whole number of a JSON body", nil, "1", "Heldwhole#initialize(item)"],
  ["a number with a part of a JSON body", nil, "1.5", "Heldpart#initialize(item)"],
  ["true of a JSON body", nil, "true", "Heldyes#initialize(item)"],
  ["no value at all", nil, "nil", "Heldnothing#initialize(item)"],
  ["a list", nil, "[\"a\", nil]", "Heldseveral#initialize(item)"],
  ["a hash", nil, "Instance[%w[ActionController::Parameters Object Kernel BasicObject]]", "Heldnested#initialize(item)"],
  ["a file of a form", nil, "Instance[%w[ActionDispatch::Http::UploadedFile Object Kernel BasicObject]]", "Heldfile#initialize(item)"],
  ["a file under a key of a form", nil, "Instance[%w[ActionDispatch::Http::UploadedFile Object Kernel BasicObject]]", "Heldinner#initialize(item)"],
  ["a file handed by name", nil, "Instance[%w[ActionDispatch::Http::UploadedFile Object Kernel BasicObject]]", "Heldnamed#initialize(item)"],
  ["the app's own symbol beside a request's text", nil, ":usual", "Heldboth#initialize(item)"]
].freeze
