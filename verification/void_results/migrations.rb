# frozen_string_literal: true

# Who reads what `change`, `up` and `down` of a migration give, against the
# void results. Each row is a migration with code around it. It runs both
# ways in Active Record with a value that notes each question it is asked.
#
#   SIGFACTORY=<checkout> bundle exec ruby migrations.rb    # activerecord and sqlite3 in GEM_PATH
$LOAD_PATH.unshift(File.join(ENV.fetch("SIGFACTORY"), "lib"))
require "sigfactory/void_results"
require "active_record"
V = Sigfactory::VoidResults
class Canary < BasicObject
  def method_missing(name, ...) = ($asked = true) && "a".public_send(name, ...)
  def respond_to_missing?(*) = true
  def !() = ($asked = true) && false
  def is_a?(one) = ($asked = true) && ::String <= one
end
def tick = Canary.new
def keep(value) = $seen << value
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Migration.verbose = false
ROWS = {
  "plain" => "def change = tick",
  "up and down" => "def up = tick\ndef down = tick",
  "down is up" => "def up = tick\ndef down = up",
  "change by up" => "def up\n  go\n  nil\nend\ndef go = nil\ndef down = tick",
  "time of up" => "def up = tick\ndef down\n  say_with_time(\"a\") { up }\nend",
  "an own revert" => "def change = tick\ndef revert(*)\n  keep(yield) if block_given?\nend",
  "an own revert, super" => "def change = tick\ndef revert(*) = super { keep(yield) }",
  "an own exec_migration" => "def change = tick\ndef exec_migration(*) = keep(change)",
  "exec_migration, super" => "def change = tick\ndef exec_migration(*) = keep(super)",
  "an own migrate" => "def change = tick\ndef migrate(way)\n  keep(change)\nend",
  "an own runner by name" => "def up = tick\ndef down = tick\ndef exec_migration(_, way) = keep(public_send(way))",
  "respond_to? and send" => "def change = tick\ndef down = keep(send(:change))",
  "a module ahead" => "def change = tick\nprepend(Module.new { def change = keep(super) })",
  "suppress" => "def up = tick\ndef down\n  keep(suppress_messages { up })\nend",
  "a class below" => "def change = tick\nclass Below < self\n  def change = keep(super)\nend"
}.freeze
ROWS.each do |name, text|
  $seen = []
  $asked = false
  klass = Class.new(ActiveRecord::Migration[8.1])
  Object.const_set(:AddShops, klass)
  klass.class_eval(text)
  runs = [klass, (klass.const_get(:Below) if klass.const_defined?(:Below, false))].compact
  runs.product(%i[up down]).each do |one, way|
    one.new.migrate(way)
  rescue StandardError => error
    warn "#{name} #{way}: #{error.class} #{error.message.lines.first}"
  end
  Object.send(:remove_const, :AddShops)
  whole = "class AddShops < ActiveRecord::Migration[8.1]\n#{text}\nend\n"
  names = %w[change up down].select { |one| text.match?(/^def #{one}\b/) }
  asked = names.map do |one|
    V::Asked.new(owner: "::AddShops", name: one, singleton: false, places: [["a.rb", whole.lines.index { _1.match?(/^def #{one}\b/) } + 1]], hidden: false, action: true, through: V::RUNS_MIGRATION, arounds: [])
  end
  void = V.new({ "a.rb" => whole }, {}, [], ->(_, above) { above == V::MIGRATION }).dropped(asked, ->(one, other) { one == other || one == "::AddShops::Below" }).map(&:name)
  read = $asked || $seen.any?
  puts format("%-5s %-24s Rails %-8s void: %s", read && void == names ? "MISS" : "", name, read ? "read" : "dropped", void.join(", "))
end
