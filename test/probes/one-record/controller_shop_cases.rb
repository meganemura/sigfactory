# frozen_string_literal: true

# A query runs the callbacks of the records it loads, and whoever listens to
# it. Such code may hold the controller, and take away what the def tested.
def self.controller(name, head, wipe = "def wipe = @sure = nil")
  ["app/controllers/#{name}_controller.rb", <<~RUBY]
    class #{name.capitalize}Controller < ActionController::Base
      #{head}
      def show = head(:ok)

      #{wipe}

      private

      def take_first = @sure = Customer.first

      def one(key)
        found = nil
        found ||= Customer.find(key) if @sure
        found.name if @sure
        found
      end
    end
  RUBY
end

SHOP = {
  "write" => {
    "app/models/holder.rb" => <<~'RUBY',
      module Holder
        class << self
          attr_accessor :one, :kept

          def say(what) = "the desk said #{what} once"
          def ask(what) = one&.public_send(what)
        end
      end
    RUBY
    **[
      controller("still", "before_action :take_first"),
      controller("called", "before_action { tap { |one| Holder.one = one } }", "def swipe = @sure = nil"),
      controller("subscribed", "before_action { ActiveSupport::Notifications.subscribe(\"sql.active_record\") { cleared } }", "def cleared = @sure = nil"),
      controller("named", "before_action { Holder.kept = method(:emptied) }", "def emptied = @sure = nil"),
      controller("deep", "before_action { tap { |one| Holder.one = one } }", "def forget = @sure = nil\n  def leave = forget"),
      controller("told", "before_action { tap { |one| Holder.one = one } }", "def told = @sure = nil"),
      controller("said", "before_action { Holder.say(\"said\") }", "def said = @sure = Customer.first"),
      controller("asked", "before_action { tap { |one| Holder.one = one }; Holder.ask(\"asked\") }", "def asked = @sure = nil")
    ].to_h
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"],
    ["app/models/customer.rb", "  include Labelled", <<~RUBY]
      after_find do
        Holder.one&.swipe
        Holder.one&.leave
        Holder.one&.instance_eval("told")
        Holder.ask("asked")
        Holder.kept&.call
      end
    RUBY
  ]
}.freeze

LIST = "[1]"
ADA = "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"
CASES = [
  ["nothing names the writer but a callback", nil, ADA, "StillController#one"],
  ["a callback of the record calls it", nil, LIST, "CalledController#one"],
  ["a block that a query runs calls it", nil, LIST, "SubscribedController#one"],
  ["a method object holds it", nil, LIST, "NamedController#one"],
  ["a method that calls it is called", nil, LIST, "DeepController#one"],
  ["a text that is run names it", nil, LIST, "ToldController#one"],
  ["a sentence holds its name", nil, ADA, "SaidController#one"],
  ["a method that sends the word it is given", nil, LIST, "AskedController#one"]
].freeze
