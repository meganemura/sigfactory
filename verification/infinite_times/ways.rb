# frozen_string_literal: true

# Ways an infinite time gets into a Postgres column, each written so that the six ways of the rule on paper do
# not see it. Prints what the column gives.
#   DATABASE_URL=postgres://... ruby ways.rb      (activerecord and pg on the load path)
require "active_record"
require "active_support/all"
require "action_controller"
ActiveRecord::Base.establish_connection(ENV.fetch("DATABASE_URL"))
ActiveRecord::Base.time_zone_aware_attributes = true
Time.zone = "UTC"
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:posts, force: true) do |t|
    t.string :title
    t.datetime :sent_at
    t.datetime :closed_at
    t.datetime :expires_at, default: Float::INFINITY
    t.date :day
    t.timestamps
  end
end
class Post < ActiveRecord::Base; end
NEVER = Float::INFINITY

def way(name)
  got = begin
    yield
  rescue StandardError, ScriptError => e
    "#{e.class}: #{e.message[0, 70]}"
  end
  puts "#{name}: #{got.inspect}"
end

def fresh(**given) = Post.create!(title: "a", **given)

puts "-- the ways in"
way("a default of the schema") { Post.create!(title: "a").reload.expires_at }
way("a default of the schema, the dumped line") { StringIO.new.tap { ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, _1) }.string[/.*expires_at.*/].strip }
way("a number written out, 1e999") { fresh(sent_at: 1e999).reload.sent_at }
way("a def of the writer that calls super") do
  one = Class.new(Post) { def self.name = "Post"; def sent_at=(value); super(value || NEVER); end }
  one.create!(title: "a", sent_at: nil).reload.sent_at
end
way("touch(time:)") { fresh.tap { _1.touch(time: NEVER) }.reload.updated_at }
way("touch_all(time:)") { fresh.then { |one| Post.where(id: one.id).touch_all(time: NEVER); one.reload.updated_at } }
way("a computed key of a written hash") { %w[sent].then { |(step)| fresh.tap { |one| one.update!("#{step}_at": NEVER) }.reload.sent_at } }
way("a computed whole name") { :sent_at=.then { |name| fresh.tap { |one| one.public_send(name, NEVER); one.save! }.reload.sent_at } }
way("whole SQL from another column") { fresh.then { |one| Post.connection.execute("UPDATE posts SET closed_at = expires_at WHERE id = #{one.id}"); one.reload.closed_at } }
way("whole SQL, 'inf' as a float") { fresh.then { |one| Post.where(id: one.id).update_all("closed_at = to_timestamp('inf'::float8)"); one.reload.closed_at } }
way("whole SQL, a text column") { fresh.then { |one| one.update!(title: %w[infin ity].join); Post.where(id: one.id).update_all("closed_at = title::timestamp"); one.reload.closed_at } }
way("a scope's hash") { { sent_at: NEVER }.then { |held| Post.where(held).create!(title: "b").reload.sent_at } }
way("create_with") { { sent_at: NEVER }.then { |held| Post.create_with(held).create!(title: "b").reload.sent_at } }
way("from_json") { Post.new.from_json({ sent_at: %w[infin ity].join }.to_json).sent_at }
way("the column of a method's name on another object") { Struct.new(:created_at).new(NEVER).then { |plan| fresh(sent_at: plan.created_at).reload.sent_at } }
way("params that are a plain hash") { { "sent_at" => %w[infin ity].join }.with_indifferent_access.then { |params| Post.new(params).sent_at } }
way("permit_all_parameters") { ActionController::Parameters.permit_all_parameters = true; Post.new(ActionController::Parameters.new(sent_at: %w[infin ity].join)).sent_at }
ActionController::Parameters.permit_all_parameters = false
way("permit of a whole hash") { ActionController::Parameters.new(post: { sent_at: %w[infin ity].join }).permit(post: {}).then { Post.new(_1[:post]).sent_at } }
way("raw params") { Post.new(ActionController::Parameters.new(sent_at: "x")).sent_at }
way("alias_attribute") { Post.alias_attribute(:shown_at, :sent_at); fresh(shown_at: NEVER).reload.sent_at }
way("delegate of the writer with a prefix") { Class.new { attr_accessor :post; delegate :sent_at=, to: :post, prefix: true }.new.then { |held| held.post = fresh; held.post_sent_at = NEVER; held.post.save!; held.post.reload.sent_at } }
way("YAML .inf") { fresh(**YAML.load("sent_at: .inf", symbolize_names: true)).reload.sent_at }
way("a day by .inf") { fresh(day: YAML.load(".inf")).reload.day }

puts "-- lengths and sums"
way("Time + infinity") { Time.now + NEVER }
way("TimeWithZone + infinity") { Time.current + NEVER }
way("since(infinity)") { Time.current.since(NEVER) }
way("Time#since(infinity)") { Time.now.since(NEVER) }
way("infinity.days.from_now") { NEVER.days.from_now }
way("infinity.seconds.ago") { NEVER.seconds.ago }
way("infinity.years.from_now") { NEVER.years.from_now }
way("Date + infinity") { Date.today + NEVER }
way("advance(days: infinity)") { Time.current.advance(days: NEVER) }
way("change(year: infinity)") { Time.current.change(year: NEVER) }
way("Time.at(infinity)") { Time.at(NEVER) }
way("DateTime.now.since(infinity)") { DateTime.now.since(NEVER) }
way("Date.today.since(infinity)") { Date.today.since(NEVER) }
way("Time.zone.parse") { Time.zone.parse("infinity") }
way("a string's to_time") { "infinity".to_time }

puts "-- strings in memory"
["infinity", "-infinity", "Infinity", " infinity", "+infinity", "infinity BC", "never", "", "2024 BC", "294277-01-01"].each { |text| way(text.inspect) { Post.new(sent_at: text).then { [_1.sent_at, _1.tap(&:save!).reload.sent_at] } } }
way("5") { Post.new(sent_at: 5).sent_at }
