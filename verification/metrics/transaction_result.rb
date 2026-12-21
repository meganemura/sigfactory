# frozen_string_literal: true

require "active_record"

base = ActiveRecord::Base
base.establish_connection(adapter: "sqlite3", database: ":memory:")
base.with_connection do |db|
  db.execute("CREATE TABLE entries (n integer)")
  insert = -> { db.execute("INSERT INTO entries VALUES (1)") }
  count = -> { db.select_value("SELECT COUNT(*) FROM entries") }
  marker = Object.new
  raise unless base.transaction { marker }.equal?(marker)
  raise unless base.transaction { false }.equal?(false)
  result = base.transaction do
    insert.call
    raise ActiveRecord::Rollback
  end
  raise unless result.nil? && count.call.zero?

  result = base.transaction do |tx|
    insert.call
    tx.after_commit { raise ActiveRecord::Rollback }
    marker
  end
  raise unless result.nil? && count.call == 1

  base.transaction do
    result = base.transaction do
      insert.call
      raise ActiveRecord::Rollback
    end
    raise unless result.nil?
  end
  raise unless count.call == 2
  begin
    base.transaction { raise ArgumentError }
    raise "missing exception"
  rescue ArgumentError
    # No normal return.
  end
end
puts ActiveRecord.version
