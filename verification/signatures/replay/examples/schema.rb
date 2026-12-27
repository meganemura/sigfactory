# Exercise the schema DSL with an isolated in-memory connection.
require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
p [RUBY_VERSION,ActiveRecord.version.to_s,ActiveRecord::Schema.method(:define).source_location]
[ActiveRecord::Schema,ActiveRecord::Schema[7.0],ActiveRecord::Schema[8.1]].each do |schema|
  schema.define do |arg|
    raise unless equal?(arg) && is_a?(ActiveRecord::Migration::Current) && is_a?(ActiveRecord::Migration)
    p [self.class.superclass, arg.equal?(self)]
  end
end
