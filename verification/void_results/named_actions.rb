# frozen_string_literal: true

# An action whose value some code reads by a name written in the text, against
# the void results. A void action says that nobody reads what it gives, and
# `kind: :create` is data, so the rule has to tell a symbol that a call takes
# for a method from one that it does not. Each row is a controller of its own
# in a booted shop, and Rails says whether the value was read: the action
# gives one of two values, and `$seen` or the response holds it.
#
#   SIGFACTORY=<checkout> ruby verification/void_results/named_actions.rb APP
#
# APP is a copy of test/fixture/shop with its database, and is written to.
require "fileutils"
require "json"
require "open3"
app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
# name => [the lines of the controller, code outside it]. ACT is the action.
ROWS = {
  # Nobody reads these. They have to stay void, or the rows below say nothing.
  "plain" => ["", ""],
  "kind" => ["after_action { $other = { kind: :ACT } }", ""],
  "only" => ["before_action :go, only: :ACT\n  private def go = nil", ""],
  "a callback" => ["before_action :go\n  after_action :ACT, only: []\n  private def go = nil", ""],
  # Conditions.
  "if" => ["after_action :go, if: :ACT\n  private def go = $seen << 1", ""],
  "if, a list" => ["after_action :go, if: [:ACT]\n  private def go = $seen << 1", ""],
  "with_options" => ["with_options(if: :ACT) { after_action :go }\n  private def go = $seen << 1", ""],
  "with_options, its own" => ["with_options if: :ACT do |all|\n    all.after_action :go\n  end\n  private def go = $seen << 1", ""],
  "if in a constant" => ["WHEN = { if: :ACT }.freeze\n  after_action :go, **WHEN\n  private def go = $seen << 1", ""],
  "if in a concern" => ["include CONCERN", "module CONCERN\n  extend ActiveSupport::Concern\n  included { after_action :go, if: :ACT }\n  private def go = $seen << 1\nend"],
  "if in a concern, lines" => ["include CONCERN", "module CONCERN\n  extend ActiveSupport::Concern\n  included do\n    after_action :go, if: :ACT\n  end\n  private def go = $seen << 1\nend"],
  "if by included" => ["include CONCERN", "module CONCERN\n  def self.included(base)\n    base.after_action :go, if: :ACT\n  end\n  private def go = $seen << 1\nend"],
  "if by a class method" => ["extend CONCERN\n  watched\n  private def go = $seen << 1", "module CONCERN\n  def watched = after_action(:go, if: :ACT)\nend"],
  "if from outside" => ["private def go = $seen << 1", "CONTROLLER.after_action :go, if: :ACT"],
  "set_callback if" => ["set_callback :process_action, :after, :go, if: :ACT\n  private def go = $seen << 1", ""],
  "skip if" => ["before_action :go\n  skip_before_action :go, if: :ACT\n  private def go = $seen << 1", ""],
  # Macros of Rails that take the name of a method.
  "rate_limit by" => ["rate_limit to: 100, within: 1.minute, by: :ACT, store: STORE", ""],
  "rate_limit with" => ["rate_limit to: 0, within: 1.minute, with: :ACT, store: STORE", ""],
  "allow_browser" => ["allow_browser versions: { chrome: 999 }, block: :ACT", ""],
  "delegate_missing_to" => ["delegate_missing_to :ACT\n  after_action { $seen << 1 if respond_to?(:upcase) }", ""],
  "delegate to" => ["delegate :to_s, to: :ACT, prefix: :its\n  after_action { $seen << its_to_s }", ""],
  "helper_attr" => ["helper_attr :ACT\n  after_action { $seen << view_context.ACT }", ""],
  "helper_method" => ["helper_method :ACT\n  after_action { $seen << view_context.ACT }", ""],
  "layout" => ["layout :ACT\n  def self.reads = true", ""],
  # Methods of the app's own that run the name they are given.
  "own macro" => ["def self.watch(name) = after_action { $seen << send(name) }\n  watch :ACT", ""],
  "own macro of a concern" => ["include CONCERN\n  watch :ACT", "module CONCERN\n  extend ActiveSupport::Concern\n  class_methods do\n    def watch(name) = after_action { $seen << public_send(name) }\n  end\nend"],
  "own method" => ["after_action { keep(:ACT) }\n  private def keep(name) = $seen << public_send(name)", ""],
  "another object" => ["after_action { CONCERN.keep(self, :ACT) }", "module CONCERN\n  def self.keep(page, name) = $seen << page.public_send(name)\nend"],
  "own list" => ["KEPT = %i[ACT].freeze\n  after_action { KEPT.each { $seen << public_send(_1) } }", ""],
  "own constant" => ["KEPT = :ACT\n  after_action { $seen << public_send(KEPT) }", ""],
  "own local" => ["after_action do\n    name = :ACT\n    $seen << public_send(name)\n  end", ""],
  "own list, map" => ["after_action { $seen.concat(%i[ACT].map { |name| public_send(name) }) }", ""],
  "own keyword" => ["after_action { keep(from: :ACT) }\n  private def keep(from:) = $seen << method(from).call", ""],
  "own words" => ["after_action { %w[ACT].each { |name| $seen << public_send(name) } }", ""],
  # The name handed to Ruby.
  "send" => ["after_action { $seen << send(:ACT) }", ""],
  "a splat" => ["after_action { $seen << send(*[:ACT]) }", ""],
  "to_proc" => ["after_action { $seen << :ACT.to_proc.call(self) }", ""],
  "then" => ["after_action { $seen << self.then(&:ACT) }", ""],
  "a method, by &" => ["after_action { $seen << [1].map { method(:ACT).call }.first }", ""],
  "to_enum" => ["after_action { $seen << to_enum(:ACT).each { nil } }", ""],
  "enum_for" => ["after_action { $seen << enum_for(:ACT).each { nil } }", ""],
  "a safe send" => ["after_action { $seen << self&.public_send(:ACT) }", ""],
  "with an alias" => ["def self.reads_alias = true\n  after_action { $seen << other_ACT }", "CONTROLLER.class_eval { alias_method :other_ACT, :ACT; private :other_ACT }"],
  "bind" => ["after_action { $seen << self.class.instance_method(:ACT).bind_call(self) }", ""],
  "as_json" => ["after_action { $seen << Struct.new(:page) { def ACT = page.ACT }.new(self).ACT }", ""],
  # Keywords and the number of arguments.
  "a keyword splat" => ["after_action { |page| CONCERN.keep(page) }", "module CONCERN\n  def self.keep(page, **more) = $seen << page.ACT(**more)\nend"],
  "a list splat" => ["after_action { |page| CONCERN.keep(page) }", "module CONCERN\n  def self.keep(page, *more) = $seen << page.ACT(*more)\nend"],
  "all of them" => ["after_action { |page| CONCERN.keep(page) }", "module CONCERN\n  def self.keep(page, ...) = $seen << page.ACT(...)\nend"],
  "a block" => ["after_action { |page| CONCERN.keep(page) }", "module CONCERN\n  def self.keep(page) = $seen << page.ACT { 1 }\nend"],
  # A constant that no text assigns, which is no class.
  "const_set" => ["after_action { |page| CONCERN.set(page) }", "module CONCERN\n  def self.set(page)\n    remove_const(:Page) if const_defined?(:Page)\n    const_set(:Page, page)\n    $seen << Page.ACT\n  end\nend"],
  "a class that forwards" => ["after_action { |page| CONCERN.set(page) }", "module CONCERN\n  def self.set(page)\n    @page = page\n    $seen << CONCERN.ACT\n  end\n  def self.method_missing(name, ...) = @page.public_send(name, ...)\n  def self.respond_to_missing?(*) = true\nend"],
  "a class that delegates" => ["after_action { |page| CONCERN.page = page; CONCERN.look }", "module CONCERN\n  class << self\n    attr_accessor :page\n    delegate_missing_to :page\n    def look = $seen << CONCERN.ACT\n  end\nend"],
}.freeze
own = ->(at) { format("row%02d", at) }
put = lambda do |path, text|
  FileUtils.mkdir_p(File.dirname(File.join(app, path)))
  File.write(File.join(app, path), text)
end
ROWS.each_value.with_index do |(lines, outside), at|
  id = own.(at)
  named = ->(text) { text.gsub("ACT", "act_#{id}").gsub("CONCERN", "Concern#{id.capitalize}").gsub("CONTROLLER", "#{id.capitalize}Controller").gsub("STORE", "ActiveSupport::Cache::MemoryStore.new") }
  body = "  def act_#{id}\n    render(plain: \"a\") unless performed?\n    Rails.cache.fetch(\"a\") { [1, \"a\"].sample }\n  end\n"
  text = "class #{id.capitalize}Controller < ApplicationController\n  #{named.(lines)}\n\n  public\n\n#{body}end\n"
  text += "#{named.(outside)}\n" if outside.start_with?("CONTROLLER")
  put.("app/controllers/#{id}_controller.rb", text)
  put.("app/controllers/concerns/concern_#{id}.rb", "#{named.(outside)}\n") if outside.start_with?("module")
end
routes = File.join(app, "config/routes.rb")
lines = ROWS.size.times.map { "  get \"#{own.(_1)}\", to: \"#{own.(_1)}#act_#{own.(_1)}\"\n" }.join
File.write(routes, File.read(routes).sub(/^end\s*\z/, "#{lines}end\n")) unless File.read(routes).include?("act_row00")
config = File.join(app, "config/sigfactory.rb")
File.write(config, "#{File.read(config)}\nSigfactory.infer_types = true\n") unless File.read(config).include?("infer_types")
put.("tmp/named_go.rb", <<~RUBY)
  $seen = []
  # The value says on its own that something asked it a question.
  $asked = false
  class Canary < BasicObject
    def method_missing(name, ...) = ($asked = true) && "a".public_send(name, ...)
    def respond_to_missing?(*) = true
    def !() = ($asked = true) && false
    def nil? = ($asked = true) && false
    def is_a?(one) = ($asked = true) && ::String <= one
  end
  Rails.cache.define_singleton_method(:fetch) { |*| Canary.new }
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.host = "localhost"
  Rails.application.config.hosts.clear
  #{ROWS.size}.times do |at|
    id = format("row%02d", at)
    $seen.clear
    $asked = false
    begin
      session.get("/\#{id}", headers: { "User-Agent" => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/100.0.0.0 Safari/537.36" })
      puts "RAILS \#{id} \#{session.response.status} \#{$asked || $seen.any? ? "read" : "dropped"}"
    rescue Exception => error
      puts "RAILS \#{id} \#{error.class} \#{$asked || $seen.any? ? "read" : "dropped"}"
    end
  end
RUBY
rails, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "tmp/named_go.rb", chdir: app)
FileUtils.rm_f(File.join(app, "tmp/named_go.rb"))
read = rails.scan(/^RAILS (\S+) (\S+) (\S+)$/).to_h { |id, status, how| [id, [status, how]] }
warn rails.lines.last(8).join if read.size < ROWS.size
out, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_VOID_RESULTS" => "1", "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn out.lines.last(2).join
tally = Hash.new(0)
ROWS.each_key.with_index do |name, at|
  id = own.(at)
  file = Dir[File.join(app, "sig/sigfactory/**/#{id}_controller.rbs")].first
  type = file ? File.read(file)[/def act_#{id}: .*-> (.*)$/, 1] : "none"
  status, how = read.fetch(id, ["?", "?"])
  say = if type == "void" then how == "read" ? "MISS" : "void" else how == "read" ? "kept" : "loss" end
  tally[say] += 1
  puts format("%-5s %-26s %-8s Rails %s %s", say, name, type, status, how)
end
puts tally.map { |say, count| "#{count} #{say}" }.join(", ")
