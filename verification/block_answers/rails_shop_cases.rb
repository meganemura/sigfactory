# frozen_string_literal: true

# One booted copy of the fixture shop, each form a method of its own that hands on what its block
# gives through a method of Rails. The expression says "same" when the caller has the object its
# block gave, else what it got.
BODIES = {
  "right, a yield" => ["yield"],
  "a transaction" => ["Order.transaction { yield }"],
  "a transaction rolled back by the caller" => ["Order.transaction { yield }", "raise ActiveRecord::Rollback"],
  "a transaction rolled back by the def" => ["Order.transaction { yield; raise ActiveRecord::Rollback }"],
  "a new transaction" => ["Order.transaction(requires_new: true) { yield }", "raise ActiveRecord::Rollback"],
  "the transaction of all" => ["ApplicationRecord.transaction { yield }", "raise ActiveRecord::Rollback"],
  "the transaction of an order" => ["Order.new.transaction { yield }", "raise ActiveRecord::Rollback"],
  "the transaction of the connection" => ["Order.connection.transaction { yield }", "raise ActiveRecord::Rollback"],
  "a lock of an order" => ["Order.first.with_lock { yield }", "raise ActiveRecord::Rollback"],
  "a kept value" => ["Rails.cache.fetch(\"one\") { yield }"],
  "a kept value, there" => ["(Rails.cache.write(\"one\", 2); Rails.cache.fetch(\"one\") { yield })"],
  "a language" => ["I18n.with_locale(:en) { yield }"],
  "a zone" => ["Time.use_zone(\"UTC\") { yield }"],
  "an event" => ["ActiveSupport::Notifications.instrument(\"one\") { yield }"],
  "with no cache" => ["Order.uncached { yield }"],
  "with a cache" => ["Order.cache { yield }"],
  "with no scope" => ["Order.unscoped { yield }"],
  "in a scope" => ["Order.all.scoping { yield }"],
  "with no touch" => ["Order.no_touching { yield }"],
  "no warnings" => ["silence_warnings { yield }"],
  "a failure let go" => ["suppress(ArgumentError) { yield }", "raise ArgumentError"],
  "a failure said" => ["Rails.error.handle { yield }", "raise \"a\""],
  "a failure said, with another value" => ["Rails.error.handle(fallback: -> { 2 }) { yield }", "raise \"a\""],
  "a failure said and raised" => ["Rails.error.record { yield }"],
  "a try" => ["Order.first.try { yield }"],
  "a try on nil" => ["nil.try { yield }"],
  "a then" => ["Order.first.then { yield }"],
  "a presence" => ["Order.first&.then { yield }"],
  "a with" => ["Order.new.with(id: 1) { yield }"],
  "with options" => ["Order.with_options(a: 1) { yield }"],
  "a log" => ["Rails.logger.silence { yield }"],
  "a log with tags" => ["ActiveSupport::TaggedLogging.new(Logger.new(nil)).tagged(\"a\") { yield }"],
  "a wrap" => ["Rails.application.executor.wrap { yield }"],
  "a wrap of the reloader" => ["Rails.application.reloader.wrap { yield }"],
  "a setting" => ["Current.set(user: nil) { yield }"],
  "a timeout" => ["Timeout.timeout(5) { yield }"],
  "a file" => ["Tempfile.create(\"one\") { yield }"],
  "a folder" => ["Dir.mktmpdir { yield }"],
  "a connection" => ["Order.connection_pool.with_connection { yield }"],
  "a role" => ["Order.connected_to(role: :writing) { yield }"],
  "a find" => ["Order.where(id: 0).first || yield"],
  "a list" => ["Order.all.each { yield }"],
  "a new order" => ["Order.new { yield }"],
  "a find or make" => ["Order.find_or_initialize_by(id: 0) { yield }"],
  "a bench" => ["Benchmark.realtime { yield }"],
  "a kept value of a hash" => ["{ one: 2 }.fetch(:one) { yield }"],
  "a delete" => ["{ one: 2 }.delete(:one) { yield }"]
}.freeze
DEFS = BODIES.values.each_with_index.map { |(body, _), i| "  def held#{i} = #{body}\n" }.join
FILES = { "app/models/hold.rb" => "class Hold\n  attr_reader :given\n\n  def note(one) = @given = one\n\n#{DEFS}end\n" }.freeze
CASES = BODIES.each_with_index.map do |(name, (_, last)), i|
  value = "one = Hold.new; got = one.held#{i} { one.note(Object.new)#{"; #{last}" if last} }; one.given.equal?(got) ? \"same\" : [one.given.class, got.class.name || got.class.superclass.name, got.nil?].inspect"
  [name, nil, value, "Hold#held#{i}"]
end
SHOP = { "write" => FILES }.freeze
