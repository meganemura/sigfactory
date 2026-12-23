# frozen_string_literal: true

# The places that write a method's result type under another owner. The word
# `self` in it then means that owner. Rails runs each copy, and the class of
# what it gives stands beside the declaration.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby copies.rb APP
require "fileutils"
require "open3"

app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
raise "#{app} is there" if File.exist?(app)

system("cp", "-a", ENV.fetch("SHOP"), app) or raise
FileUtils.rm_rf(File.join(app, "sig", "sigfactory"))
{
  "app/models/listed_order.rb" => "class ListedOrder < ApplicationRecord\n  self.table_name = \"orders\"\n  def self.listed = [self]\nend\n",
  "app/models/listed_note.rb" => "class ListedNote\n  def me = [self]\nend\n",
  "app/models/listed_holder.rb" => "class ListedHolder\n  delegate :me, to: :held\n  def held = ListedNote.new\nend\n",
  "app/models/listed_current.rb" => "class ListedCurrent < ActiveSupport::CurrentAttributes\n  attribute :note\n  def mine = [self]\nend\n",
  "app/controllers/listed_controller.rb" => "class ListedController < ApplicationController\n  helper_method :shown\n  def shown = [self]\nend\n",
}.each { |path, text| File.write(File.join(app, path), text) }
File.write(File.join(app, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
COPIES = {
  "a class method on a relation" => ["ListedOrder.all.listed", "listed_order.rbs", "listed", "ListedOrder::ActiveRecord_Relation"],
  "a delegate" => ["ListedHolder.new.me", "listed_holder.rbs", "me", "ListedHolder"],
  "a class method of CurrentAttributes" => ["ListedCurrent.mine", "listed_current.rbs", "self.mine", "singleton(ListedCurrent)"],
  "helper_method" => ["ListedController.new.helpers.shown", "listed_controller/helper_methods.rbs", "shown", "the view"],
}.freeze
File.write(File.join(app, "go.rb"), COPIES.values.map { |code, *| "one = #{code}.first\nputs \"RUBY \#{Module === one ? \"singleton(\#{one})\" : one.class}\"\n" }.join)
log, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "go.rb", chdir: app)
gave = log.scan(/^RUBY (.*)$/).flatten
warn log.lines.last(4).join if gave.size < COPIES.size
said, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLER_VERSION" => nil }, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn said.lines.last(2).join
COPIES.each_with_index do |(name, (_, file, method, owner)), at|
  type = File.read(File.join(app, "sig/sigfactory", file))[/def #{Regexp.escape(method)}: .* -> (.*)$/, 1]
  puts format("%-38s declared %-16s self there: %-36s Ruby: [%s]", name, type, owner, gave[at])
end
