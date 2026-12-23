# frozen_string_literal: true

# A booted shop whose code reads what an action, a job, or a method that
# Rails calls by its name gives, against the void results it writes. Every
# file says in Ruby itself what it read: `ruby built_shop.rb APP` writes the
# files into APP (a copy of test/fixture/shop with its database), runs them
# in Rails, writes the signatures with SIGFACTORY_VOID_RESULTS=1, and
# compares.
#
#   SIGFACTORY=<checkout> ruby verification/void_results/built_shop.rb APP
require "fileutils"; require "open3"; require "json"
app = File.expand_path(ARGV.fetch(0)); tree = ENV.fetch("SIGFACTORY")
VALUE = "Rails.cache.fetch(\"a\") { [1, \"a\"].sample }"
# name => [the controller's own lines, code elsewhere]
EVERY = {
  "plain" => ["", ""],
  "sent_by_symbol" => ["after_action { |controller| Peek.sent_by_symbol(controller) }", "def self.sent_by_symbol(controller) = $seen << controller.send(:act_sent_by_symbol)"],
  "sent_by_text" => ["after_action { |controller| Peek.sent_by_text(controller) }", "def self.sent_by_text(controller) = $seen << controller.public_send(\"act_sent_by_text\")"],
  "sent_on_page" => ["after_action { |controller| Peek.sent_on_page(controller) }", "def self.sent_on_page(page) = $seen << page.send(:act_sent_on_page)"],
  "method_object" => ["after_action { |controller| Peek.method_object(controller) }", "def self.method_object(controller) = $seen << controller.method(:act_method_object).call"],
  "called_on_controller" => ["after_action { |controller| Peek.called_on_controller(controller) }", "def self.called_on_controller(controller) = $seen << controller.act_called_on_controller"],
  "called_on_page" => ["after_action { |controller| Peek.called_on_page(controller) }", "def self.called_on_page(page) = $seen << page.act_called_on_page"],
  "called_in_tap" => ["after_action { tap { |page| $seen << page.act_called_in_tap } }", ""],
  "called_on_a_local" => ["after_action :look\n  def look\n    me = self\n    $seen << me.act_called_on_a_local\n  end\n  private :look", ""],
  "around_by_name" => ["around_action :wrap\n  private def wrap = $seen << yield", ""],
  "around_that_drops" => ["around_action :wrap\n  private def wrap\n    yield\n    nil\n  end", ""],
  "around_block" => ["around_action { |_controller, run| $seen << run.call }", ""],
  "around_class" => ["around_action PeekAround", ""],
  "around_object" => ["around_action PeekAround.new", ""],
  "around_through_a_method" => ["around_action :wrap\n  private def wrap(&run) = keep(run)\n  private def keep(run) = $seen << run.call", ""],
  "around_through_yield" => ["around_action :wrap\n  private def wrap = keep { yield }\n  private def keep = $seen << yield", ""],
  "process_action" => ["def process_action(*) = $seen << super", ""],
  "send_action" => ["def send_action(*) = $seen << super", ""],
  "child_that_reads" => ["", "class ::ChildThatReadsController < ActChildThatReadsController\n    def act_child_that_reads = $seen << super\n  end"],
}.freeze
# process_action and send_action are asked by name, so either one that reads
# keeps every action of the app: leave them out to see the others.
ACTIONS = EVERY.reject { |name, _| ENV.fetch("WITHOUT", "").split(",").include?(name) }.freeze
JOBS = {
  "plain" => "",
  "around_block" => "around_perform { |_job, run| $seen << run.call }",
  "around_by_name" => "around_perform :wrap\n  def wrap = $seen << yield",
}.freeze
OTHERS = <<~R
  class Peek
  #{ACTIONS.values.map { "  #{_1.last}\n" }.join}
  end
  class PeekAround
    def self.around(_controller) = $seen << yield
    def around(_controller) = $seen << yield
  end
R
# Rails calls these by their names, and the shop calls another class's
# method of the name and drops what it gives.
CALLED = {
  "call" => ["def self.call(_env) = pong", "Rails.application.routes.append { get \"ping\", to: NamedCall }"],
  "matches?" => ["def self.matches?(_request) = pong", ""],
  "cast" => ["def cast(value) = pong(value)", ""],
}.freeze

camel = ->(name) { name.split("_").map(&:capitalize).join }
write = ->(path, text) { FileUtils.mkdir_p(File.dirname(File.join(app, path))); File.write(File.join(app, path), text) }
ACTIONS.each { |name, (own, _)| write.("app/controllers/act_#{name}_controller.rb", "class Act#{camel.(name)}Controller < ApplicationController\n  #{own}\n\n  def act_#{name}\n    render(plain: \"a\") unless performed?\n    #{VALUE}\n  end\nend\n") }
JOBS.each { |name, own| write.("app/jobs/job_#{name}.rb", "class Job#{camel.(name)} < ActiveJob::Base\n  #{own}\n  def perform(_row)\n    #{VALUE}\n  end\nend\n") }
write.("app/models/peek.rb", OTHERS.sub(/^class PeekAround.*/m, "")); write.("app/models/peek_around.rb", OTHERS[/^class PeekAround.*/m])
write.("app/models/named_call.rb", "class NamedCall\n  def self.call(_env) = Rails.cache.fetch(\"pong\") { [200, {}, [\"a\"]] }\nend\n")
write.("app/models/named_matcher.rb", "class NamedMatcher\n  def self.matches?(_request) = Rails.cache.fetch(\"yes\") { true }\nend\n")
write.("app/models/other_named.rb", "class OtherNamed\n  def self.call(row) = Rails.cache.write(\"a\", row)\n  def self.matches?(row) = Rails.cache.write(\"b\", row)\n  def self.go\n    OtherNamed.call(1)\n    OtherNamed.matches?(1)\n    JobPlain.new.perform(1)\n    nil\n  end\nend\n")
routes = ACTIONS.keys.map { "  get \"act_#{_1}\", to: \"act_#{_1}#act_#{_1}\"\n" }.join + "  get \"child\", to: \"child_that_reads#act_child_that_reads\"\n  get \"ping\", to: NamedCall\n  get \"yes\", to: \"act_plain#act_plain\", constraints: NamedMatcher\n"
file = File.join(app, "config/routes.rb"); File.write(file, File.read(file).sub(/^end\s*\z/, "#{routes}end\n")) unless File.read(file).include?("act_plain")
config = File.join(app, "config/sigfactory.rb"); File.write(config, File.read(config) + "\nSigfactory.infer_types = true\n") unless File.read(config).include?("infer_types")
write.("tmp/built_go.rb", <<~R)
  $seen = []
  session = ActionDispatch::Integration::Session.new(Rails.application); session.host = "localhost"; Rails.application.config.hosts.clear rescue nil
  #{ACTIONS.keys.inspect}.each { |name| $seen.clear; session.get(name == "child_that_reads" ? "/child" : "/act_\#{name}"); puts "RAILS \#{name} \#{session.response.status} \#{$seen.any? { |v| v == 1 || v == "a" || v.is_a?(Array) } ? "read" : "dropped"}" rescue puts("RAILS \#{name} \#{$!.class} \#{$!.message.lines.first}") }
  #{JOBS.keys.inspect}.each { |name| $seen.clear; ActiveJob::Base.queue_adapter = :inline; Object.const_get("Job" + name.split("_").map(&:capitalize).join).perform_later(1); puts "RAILS job_\#{name} 200 \#{$seen.empty? ? "dropped" : "read"}" rescue puts("RAILS job_\#{name} \#{$!.class} \#{$!.message.lines.first}") }
  session.get("/ping"); puts "RAILS call \#{session.response.status} read"; session.get("/yes"); puts "RAILS matches? \#{session.response.status} read"
R
rails, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "tmp/built_go.rb", chdir: app)
FileUtils.rm_f(File.join(app, "tmp/built_go.rb"))
read = rails.scan(/^RAILS (\S+) (\S+) (.*)$/).to_h { [_1, [_2, _3]] }
warn rails.lines.last(8).join if read.size < ACTIONS.size + JOBS.size
out, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_VOID_RESULTS" => "1", "SIGFACTORY_CHECKER" => "scarp" }, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
warn out.lines.last(2).join
rbs = Dir[File.join(app, "sig/sigfactory/**/*.rbs")].to_h { [File.basename(_1, ".rbs"), File.read(_1)] }
given = ->(file, name) { rbs.fetch(file, "")[/def (?:self\.)?#{Regexp.escape(name)}: .*-> (.*)$/, 1] || "none" }
rows = ACTIONS.keys.map { [_1, given.("act_#{_1}_controller", "act_#{_1}")] } + JOBS.keys.map { ["job_#{_1}", given.("job_#{_1}", "perform")] } + [["call", given.("named_call", "call")], ["matches?", given.("named_matcher", "matches?")]]
rows.each { |name, type| status, how = read.fetch(name, ["?", "?"]); puts format("%-7s %-26s %-10s Rails %s %s", type == "void" && how == "read" ? "MISS" : "", name, type, status, how) }
