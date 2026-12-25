# frozen_string_literal: true

# A controller tests a variable, and another object that reached the controller in another way than by `self` clears it before the read.
# `take` then gets nil. "right" must be ::Customer; every other one is wrong where it has no nil.
WAYS = {
  "right" => ["1", ""],
  "tap" => ["tap { |one| Kept.owner = one }", "Kept.owner&.wipe_tap"],
  "itself" => ["Kept.owner = itself", "Kept.owner&.wipe_itself"],
  "view_context" => ["Kept.owner = view_context", "Kept.owner&.controller&.wipe_view_context"],
  "request" => ["1", "Kept.asked&.controller_instance&.wipe_request"],
  "kept_block" => ["Kept.owner = -> { wipe_kept_block }", "Kept.owner&.call"]
}.freeze
camel = ->(name) { name.split("_").map(&:capitalize).join }
ways = ENV["ONLY"] ? WAYS.slice("right", *ENV["ONLY"].split(",")) : WAYS
files = ways.to_h do |name, (line, _)|
  ["app/controllers/way_#{name}_controller.rb", <<~RUBY]
    class Way#{camel.(name)}Controller < ActionController::Base
      def show
        @top_#{name} = Customer.first
        #{line}
        if @top_#{name}
          Clearer.new.clear
          take_#{name}(@top_#{name})
        end
        head(:ok)
      end
      def wipe_#{name} = @top_#{name} = nil

      private

      def take_#{name}(one) = one
    end
  RUBY
end
files["app/models/kept.rb"] = "class Kept < ActiveSupport::CurrentAttributes\n  attribute :owner, :asked\nend\n"
files["app/models/clearer.rb"] = "class Clearer\n  def clear\n#{ways.values.map(&:last).reject(&:empty?).map { "    #{_1}\n" }.join}    nil\n  end\nend\n"
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => files, "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]] }.freeze
ADA = "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"
CASES = ways.keys.map { |name| [name, nil, name == "right" ? ADA : "nil", "Way#{camel.(name)}Controller#take_#{name}(one)"] }.freeze
