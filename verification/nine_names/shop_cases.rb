# frozen_string_literal: true

# One of nine names (`!`, `!=`, `equal?`, `is_a?`, `kind_of?`, `instance_of?`,
# `nil?`, `present?`, `blank?`) on a value with no type. In each form a value
# that the app's text gives answers the name with something that is not true or
# false. One booted shop a form (`ONLY` picks one, `NAMES=1` lists them).
# `values.rb` prints what Ruby gives.
# [name, files, the reader's body, x at run time, value]
PROXY = "class CrateProxy < BasicObject\nend\n"
FORMS = [
  ["control", {}, "x.nil?", "1", "false"],
  # A body in the process that is not read.
  ["an own body under a prepended one", { "app/models/crate.rb" => "class Crate\n  def nil? = 3\nend\n", "app/models/crate_front.rb" => "module CrateFront\n  def nil? = super\nend\n", "config/initializers/crate.rb" => "Rails.application.config.to_prepare { Crate.prepend(CrateFront) }\n" }, "x.nil?", "Crate.new", "3"],
  # A body that was read by hand calls a method that a class below answers.
  ["a String with its own empty?", { "app/models/crate.rb" => "class Crate < String\n  def empty? = 3\nend\n" }, "x.blank?", "Crate.new(\"a\")", "3"],
  ["a class with its own ==", { "app/models/crate.rb" => "class Crate\n  def self.==(other) = 3\nend\n" }, "x.is_a?(Crate)", "Time.zone.now", "3"],
  ["a body that calls its own raise", { "app/models/crate.rb" => "class Crate\n  def raise(*) = 3\n  def nil? = raise\nend\n" }, "x.nil?", "Crate.new", "3"],
  ["a proxy for an object with its own send", { "app/models/crate.rb" => "class Crate\n  def send(*) = 3\nend\n", "app/models/crate_proxy.rb" => "class CrateProxy < BasicObject\n  def initialize(held)\n    @held = held\n  end\n\n  def method_missing(name, *) = @held.send(name, *)\nend\n" }, "x.nil?", "CrateProxy.new(Crate.new)", "3"],
  # A class without Ruby's own methods, made where the boot did not look.
  ["a class with no methods of Ruby's, made in a method", { "app/models/crate.rb" => "class Crate\n  def self.make = Class.new(BasicObject) { def method_missing(*) = 3 }.new\nend\n" }, "x.nil?", "Crate.make", "3"],
  ["Ruby's methods taken away in a method", { "app/models/crate.rb" => "class Crate\n  def method_missing(*) = 3\n\n  def bare\n    singleton_class.class_eval { instance_methods.each { |name| undef_method(name) unless name.start_with?(\"__\") || name == :method_missing } }\n    self\n  end\nend\n" }, "x.nil?", "Crate.new.bare", "3"],
  ["a script's class below an own proxy", { "app/models/crate_proxy.rb" => PROXY, "script/crate.rb" => "class Crate < CrateProxy\n  def method_missing(*) = 3\nend\n" }, "x.nil?", "(load(\"script/crate.rb\"); Crate.new)", "3"],
  ["a script's class below a library's proxy", { "script/crate.rb" => "class Crate < ActiveSupport::OptionMerger\n  def initialize = nil\n  def method_missing(*) = 3\nend\n" }, "x.nil?", "(load(\"script/crate.rb\"); Crate.new)", "3"],
  # A name that comes from data.
  ["an OpenStruct of a parsed text", { "app/models/crate.rb" => "class Crate\n  def self.make(text) = JSON.parse(text, object_class: OpenStruct)\nend\n", "config/initializers/crate.rb" => "require \"ostruct\"\n" }, "x.nil?", "Crate.make('{\"nil?\":3}')", "3"],
  ["a method by a name that is handed over", { "app/models/crate.rb" => "class Crate\n  def make(name) = define_singleton_method(name) { 3 }\nend\n" }, "x.nil?", "Crate.new.tap { _1.make([\"nil\", \"?\"].join) }", "3"],
  # A transaction of Active Record's.
  ["the transaction of an event", { "app/models/crate.rb" => "class Crate\n  def self.watch(kept) = ActiveSupport::Notifications.subscribe(\"sql.active_record\") { |*, payload| kept << payload[:transaction] }\nend\n" }, "x.blank?", "(k = []; s = Crate.watch(k); ApplicationRecord.transaction { ApplicationRecord.connection.execute(\"select 1\") }; ActiveSupport::Notifications.unsubscribe(s); k.compact.last)", ":fully_committed"],
  ["the transaction, by send", { "app/models/crate.rb" => "class Crate\n  def self.watch = ApplicationRecord.send(:transaction) { |held| held }\nend\n" }, "x.blank?", "Crate.watch", ":fully_committed"],
  ["a transaction in a template", { "app/views/crates/show.html.erb" => "<% ApplicationRecord.transaction do |held| %><%= CrateReader.new.held(held) %><% end %>\n" }, "x.blank?", "ApplicationRecord.transaction { _1 }", ":fully_committed"]
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "write" => FORM[1].merge("config/sigfactory.rb" => "Sigfactory.infer_types = true\n", "app/models/crate_reader.rb" => "class CrateReader\n  def held(x) = #{FORM[2]}\nend\n") }.freeze
CASES = [[FORM[0], nil, FORM[4], "CrateReader#held"]].freeze
