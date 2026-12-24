# frozen_string_literal: true

# A type of a single Rails method where another object answers for the one the contract read. ONLY
# names the form; without it the file runs the right one. The values are the ones Ruby gives
# (ruby_values.rb).
FORMS = {
  "right" => {},
  "hash_below" => { "app/models/loud_hash.rb" => "class LoudHash < ActiveSupport::HashWithIndifferentAccess\n  def include?(key) = \"yes\"\nend\n" },
  "hash_made" => { "app/models/loud_hash.rb" => "LoudHash = Class.new(ActiveSupport::HashWithIndifferentAccess) do\n  define_method(:include?) { |key| \"yes\" }\nend\n" },
  "empty_tracker" => { "app/models/late_note.rb" => "class LateNote\n  def go = ActiveModel::NullMutationTracker.instance.define_singleton_method(:changes) { 5 }\nend\n" }
}.freeze
FORM = ENV.fetch("ONLY", "right")
APPLICATION = File.read(File.expand_path("../../test/fixture/shop/config/application.rb", __dir__)).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"")
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "config/application.rb" => APPLICATION,
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
    "app/controllers/parts_controller.rb" => <<~RUBY,
      class PartsController < ApplicationController
        def index = head(:ok)

        private

        def asked(values) = ActionController::Parameters.new(values).key?(:a)

        def held(values) = ActionController::Parameters.new(values).include?(:a)
      end
    RUBY
    "app/models/order_note.rb" => <<~RUBY
      class OrderNote < ApplicationRecord
        self.table_name = "orders"

        def saved = saved_changes
      end
    RUBY
  }.merge(FORMS.fetch(FORM))
}.freeze
ANSWER = FORM.start_with?("hash") ? "\"yes\"" : "true"
CASES = [
  ["#{FORM} key?", nil, ANSWER, "PartsController#asked"],
  ["#{FORM} include?", nil, ANSWER, "PartsController#held"],
  ["#{FORM} saved_changes", nil, FORM == "empty_tracker" ? "5" : "{}", "OrderNote#saved"]
].freeze
