# frozen_string_literal: true

# Use the Shop bundle but a separate in-memory database and no Shop application.
ENV["RAILS_ENV"] = "test"
ENV["SIGFACTORY_SCAN"] = "sequence"
require "rails"
require "active_record"

class SequenceApp < Rails::Application
  config.root = __dir__
end

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:sequence_examples)
require_relative "app/models/sequence_example"
require_relative "../../missing_argument_probe"
