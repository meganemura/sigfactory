# frozen_string_literal: true

# Use the Shop bundle but a separate in-memory database and no Shop application.
ENV["RAILS_ENV"] = "test"
ENV["SIGFACTORY_SCAN"] = "readers"
require "rails"
require "active_record"

class ReadersApp < Rails::Application
  config.root = __dir__
end

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:reader_examples)
require_relative "app/models/reader_example"
if ENV["READER_OVERRIDE"] == "1"
  ReaderExample.prepend(Module.new do
    def caption
      abort "unexpected override invocation"
    end
  end)
end
require_relative "../../missing_argument_probe"
