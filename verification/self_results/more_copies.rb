# frozen_string_literal: true

# More places where a method that gives its own object is called on another
# one, in a booted copy of the shop: what the checker says of the call in a
# method of the app, beside the value Ruby gives. A row whose type does not
# hold the value is WRONG.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> [SIGFACTORY_SELF_RESULTS=1] bundle exec ruby more_copies.rb APP
require "fileutils"
require "open3"
require "json"

app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
raise "#{app} is there" if File.exist?(app)

system("cp", "-a", ENV.fetch("SHOP"), app) or raise
FileUtils.rm_rf(File.join(app, "sig", "sigfactory"))
{
  "app/models/concerns/makes_self.rb" => "module MakesSelf\n  extend ActiveSupport::Concern\n  class_methods do\n    def made = self\n    def mades = [self]\n  end\n  def mine = self\n  def mines = [self]\nend\n",
  "app/models/concerns/plain_self.rb" => "module PlainSelf\n  def ext = self\n  def exts = [self]\nend\n",
  "app/models/self_order.rb" => <<~RUBY,
    class SelfOrder < ApplicationRecord
      self.table_name = "orders"
      include MakesSelf
      extend PlainSelf
      has_many :self_lines, foreign_key: :order_id do
        def own = self
        def owns = [self]
      end
      scope :picked, -> { where(total: 5) }
      def self.whole = self
      def self.wholes = [self]
      def self.again = whole
      def self.twice = dup
      class << self
        def inner = self
        def inners = [self]
      end
    end
  RUBY
  "app/models/self_line.rb" => "class SelfLine < ApplicationRecord\n  self.table_name = \"line_items\"\n  belongs_to :self_order, foreign_key: :order_id\n  delegate :mine, :mines, to: :self_order, allow_nil: true\n  delegate :whole, :wholes, to: :class, prefix: :of\n  def self.whole = self\n  def self.wholes = [self]\nend\n",
  "app/models/self_note.rb" => "class SelfNote\n  include MakesSelf\n  def me = self\n  def mes = [self]\n  def myself = me\n  def copy = dup\nend\n",
  "app/models/self_sub_note.rb" => "class SelfSubNote < SelfNote\nend\n",
  "app/models/self_holder.rb" => <<~RUBY,
    class SelfHolder
      delegate :me, :mes, :myself, :copy, :mine, :mines, to: :held
      delegate :made, :mades, to: :kind
      delegate :me, to: :@kept, prefix: :kept
      def initialize = @kept = SelfSubNote.new
      def held = SelfSubNote.new
      def kind = SelfNote
    end
  RUBY
  "app/models/self_outer.rb" => "class SelfOuter\n  delegate :me, :mes, :myself, to: :holder\n  def holder = SelfHolder.new\nend\n",
  "app/models/self_current.rb" => "class SelfCurrent < ActiveSupport::CurrentAttributes\n  attribute :note\n  def mine = self\n  def mines = [self]\n  def again = mine\nend\n",
  "app/controllers/concerns/shows_self.rb" => "module ShowsSelf\n  extend ActiveSupport::Concern\n  included { helper_method :shown_there, :showns_there }\n  def shown_there = self\n  def showns_there = [self]\nend\n",
  "app/controllers/self_controller.rb" => "class SelfController < ApplicationController\n  include ShowsSelf\n  helper_method :shown, :showns\n  def shown = self\n  def showns = [self]\nend\n",
}.each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(app, path))); File.write(File.join(app, path), text) }
ASKED = {
  "SelfOrder" => "singleton", "SelfOrder.whole" => nil, "SelfOrder.all.whole" => nil, "SelfOrder.all.wholes" => nil, "SelfOrder.all.again" => nil, "SelfOrder.all.made" => nil, "SelfOrder.all.mades" => nil,
  "SelfOrder.all.ext" => nil, "SelfOrder.all.exts" => nil, "SelfOrder.all.inner" => nil, "SelfOrder.all.inners" => nil, "SelfOrder.where(total: 5).whole" => nil, "SelfOrder.picked.whole" => nil, "SelfOrder.picked.wholes" => nil,
  "SelfOrder.made" => nil, "SelfOrder.ext" => nil, "SelfOrder.twice" => nil, "SelfOrder.twice.new" => nil, "SelfOrder.new.mine" => nil, "SelfOrder.new.mines" => nil,
  "SelfOrder.new.self_lines.own" => nil, "SelfOrder.new.self_lines.owns" => nil, "SelfOrder.new.self_lines.whole" => nil, "SelfOrder.new.self_lines.wholes" => nil,
  "SelfLine.new(self_order: SelfOrder.new).mine" => nil, "SelfLine.new(self_order: SelfOrder.new).mines" => nil, "SelfLine.new.of_whole" => nil, "SelfLine.new.of_wholes" => nil,
  "SelfHolder.new.me" => nil, "SelfHolder.new.mes" => nil, "SelfHolder.new.myself" => nil, "SelfHolder.new.copy" => nil, "SelfHolder.new.mine" => nil, "SelfHolder.new.mines" => nil, "SelfHolder.new.made" => nil, "SelfHolder.new.mades" => nil, "SelfHolder.new.kept_me" => nil,
  "SelfOuter.new.me" => nil, "SelfOuter.new.mes" => nil, "SelfOuter.new.myself" => nil,
  "SelfCurrent.mine" => nil, "SelfCurrent.mines" => nil, "SelfCurrent.again" => nil, "SelfCurrent.instance.mine" => nil,
  "SelfController.new.helpers.shown" => nil, "SelfController.new.helpers.showns" => nil, "SelfController.new.helpers.shown_there" => nil, "SelfController.new.helpers.showns_there" => nil
}.keys.freeze
File.write(File.join(app, "app/models/self_asked.rb"), "class SelfAsked\n#{ASKED.each_with_index.map { |code, at| "  def a#{at} = (#{code})\n" }.join}end\n")
File.write(File.join(app, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
bundle = { "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp"), "BUNDLER_VERSION" => nil }
said, state = Open3.capture2e(bundle, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
abort said unless state.success?
types = File.read(File.join(app, "sig/sigfactory/self_asked.rbs")).scan(/def a(\d+): \(\) \?\{ \(\?\) -> untyped \} -> (.*)$/).to_h { |at, type| [at.to_i, type] }
File.write(File.join(app, "go.rb"), <<~RUBY)
  describe = ->(it) { Array === it ? "[\#{describe.(it.first)}]" : Module === it ? "singleton(\#{it.name || "a class with no name"})" : it.class.name || "an object of \#{it.class}" }
  #{ASKED.each_with_index.map { |code, at| "puts \"RUBY #{at} \#{describe.(begin; #{code}; rescue NoMethodError => e; e; end)}\"" }.join("\n")}
RUBY
log, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "go.rb", chdir: app)
gave = log.scan(/^RUBY (\d+) (.*)$/).to_h { |at, it| [at.to_i, it] }
warn log.lines.last(4).join if gave.size < ASKED.size
ASKED.each_with_index { |code, at| puts format("%-46s %-44s Ruby: %s", code, types[at], gave[at]) }
