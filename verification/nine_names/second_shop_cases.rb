# frozen_string_literal: true

# The second round on the names that every value answers alike: forms that the
# texts show and the rule of the head did not see. Each value answers the name
# with something that is not true, false, or nil. One booted shop a form
# (`ONLY` picks one, `NAMES=1` lists them). `FILE=second_shop_cases.rb`
# with values.rb prints what Ruby gives.
# [name, files, the reader's body, x at run time, value]
ASKED = "(k = []; s = Crate.watch(k); ApplicationRecord.transaction { ApplicationRecord.connection.execute(\"select 1\") }; Array(s).each { ActiveSupport::Notifications.unsubscribe(_1) }; $held)"
KEEP = "payload.each_value { |x| ($held = x if x.class.name == \"ActiveRecord::Transaction\") || CrateReader.new.held(x) }"
OPEN = { "config/initializers/crate.rb" => "require \"ostruct\"\n" }.freeze
FORMS = [
  ["control", {}, "x.nil?", "1", "false"],
  # The transaction of an event whose name or handler stands elsewhere.
  ["events by a list of names", { "app/models/crate.rb" => "class Crate\n  def self.watch(_) = %w[sql.active_record process_action.action_controller].map { |name| ActiveSupport::Notifications.subscribe(name) { |*, payload| #{KEEP} } }\nend\n" }, "x.blank?", ASKED, ":fully_committed"],
  ["an event of a local's name", { "app/models/crate.rb" => "class Crate\n  def self.watch(_)\n    name = \"sql.active_record\"\n    ActiveSupport::Notifications.subscribe(name) { |*, payload| #{KEEP} }\n  end\nend\n" }, "x.blank?", ASKED, ":fully_committed"],
  ["an event for a class", { "app/models/crate.rb" => "class Crate\n  def self.watch(_) = ActiveSupport::Notifications.subscribe(\"sql.active_record\", Crate)\n  def self.call(*, payload) = #{KEEP}\nend\n" }, "x.blank?", ASKED, ":fully_committed"],
  ["an event for a constant with a lambda", { "app/models/crate.rb" => "class Crate\n  SEEN = ->(*, payload) { #{KEEP} }\n  def self.watch(_) = ActiveSupport::Notifications.subscribe(\"sql.active_record\", SEEN)\nend\n" }, "x.blank?", ASKED, ":fully_committed"],
  # A name from data, by a way that the rule does not list.
  ["an OpenStruct written by send", OPEN.merge("app/models/crate.rb" => "class Crate\n  def self.make(name) = OpenStruct.new(page: 1).tap { |row| row.send(:[]=, name, 3) }\nend\n"), "x.nil?", "Crate.make([\"nil\", \"?\"].join)", "3"],
  ["an OpenStruct in a text of YAML", OPEN.merge("app/models/crate.rb" => "class Crate\n  def self.make(text) = YAML.unsafe_load(text)\nend\n"), "x.nil?", "Crate.make(\"--- !ruby/object:\" + \"OpenStruct\\nnil?: 3\\n\")", "3"],
  ["a Data of a header", { "app/models/crate.rb" => "class Crate\n  def self.make(names) = Data.define(*names).new(3)\nend\n" }, "x.nil?", "Crate.make([[\"nil\", \"?\"].join.to_sym])", "3"],
  ["a scope by a name that is handed over", { "app/models/crate.rb" => "class Crate < ApplicationRecord\n  self.table_name = \"coupons\"\n  def self.make(name) = scope(name, -> { where(percent: 3) })\nend\n" }, "x.nil?", "Crate.tap { _1.make([\"nil\", \"?\"].join) }", "[]"],
  ["a hash's block whose name another block takes", OPEN.merge("app/models/crate.rb" => "class Crate\n  def self.make(name) = Hash.new { |row, key| row = OpenStruct.new(page: 1); row[key] = 3; row }[name]\nend\n"), "x.nil?", "Crate.make([\"nil\", \"?\"].join)", "3"],
  ["a send of a kind on self", { "app/models/crate.rb" => "class Crate\n  def make(kind, name) = tap { send(kind, name) { 3 } }\nend\n" }, "x.nil?", "Crate.new.make(:define_singleton_method, [\"nil\", \"?\"].join)", "3"],
  ["a question by a name that is handed over", { "app/models/crate.rb" => "class Crate\n  def self.ask(names) = names.each { |name| define_method(:\"\#{name}?\") { 3 } }\nend\n" }, "x.nil?", "(Crate.ask([\"n\" + \"il\"]); Crate.new)", "3"],
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "write" => FORM[1].merge("config/sigfactory.rb" => "Sigfactory.infer_types = true\n", "app/models/crate_reader.rb" => "class CrateReader\n  def held(x) = #{FORM[2]}\nend\n") }.freeze
CASES = [[FORM[0], nil, FORM[4], "CrateReader#held"]].freeze
