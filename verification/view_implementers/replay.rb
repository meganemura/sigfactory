# frozen_string_literal: true

# Renames a helper's method in a copy of the fixture shop for each case of
# cases.rb and compares what the app, or its test, gives before and after.
# A rename that is written and changes the result is a HOLE in the rule that
# wrote the list of classes behind CardHelper::_View.
#
#   ruby replay.rb WORK TYDY [CASE ...]
#
# WORK is a scratch folder, TYDY a checkout of tydy. The shop's bundle must
# be installed (test/fixture/shop/.bundle/config is copied from this
# checkout) and scarp must be on the PATH. RULE=paper (the default) writes
# the list as the rule under review says, RULE=one_def as the condition
# offered in its place, RULE=none writes no list. JOBS sets how many cases
# run at once (4); a case takes about 30 seconds. CHECKOUT names another
# checkout of sigfactory to run, one whose Writer answers elsewhere?.
require "fileutils"
require "json"
require "open3"
require "shellwords"

ROOT = File.expand_path(ENV["CHECKOUT"] || "../..", __dir__)
WORK = File.expand_path(ARGV.shift || abort("usage: ruby replay.rb WORK TYDY [CASE ...]"))
TYDY = File.expand_path(ARGV.shift || abort("usage: ruby replay.rb WORK TYDY [CASE ...]"))
BASE = "#{WORK}/base"

def write(dir, files)
  files.each do |path, text|
    FileUtils.mkdir_p(File.dirname("#{dir}/#{path}"))
    File.write("#{dir}/#{path}", text)
  end
end

def sh(dir, *command, app: false, env: {})
  own = { "BUNDLE_GEMFILE" => app ? "#{dir}/Gemfile" : "#{ROOT}/Gemfile", "RAILS_ENV" => app ? "test" : nil }
  out, status = Open3.capture2e(own.merge(env), *command, chdir: dir)
  [out, status.success?]
end

# The shop with controllers, two helpers of which one calls the other, a
# view that shows it, and a database for its tests.
def build_base
  return if File.directory?(BASE)

  FileUtils.mkdir_p(WORK)
  system("cp", "-a", "#{ROOT}/test/fixture/shop", BASE, exception: true)
  FileUtils.rm_rf(["#{BASE}/.sigfactory"])
  application = File.read("#{BASE}/config/application.rb")
  frameworks = %w[action_controller/railtie action_view/railtie rails/test_unit/railtie].map { "require \"#{_1}\"\n" }.join
  write(BASE, {
    "config/application.rb" => application.sub("require \"action_mailer/railtie\"\n") { "#{frameworks}#{_1}" },
    "config/database.yml" => %w[development test].map { "#{_1}:\n  adapter: sqlite3\n  database: db/#{_1}.sqlite3\n" }.join,
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :orders, only: :show\n  resources :cards, only: :show\nend\n",
    "config/sigfactory.rb" => "#{File.read("#{BASE}/config/sigfactory.rb")}\nSigfactory.check_templates = true\nSigfactory.check_tests = true\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
    "app/controllers/cards_controller.rb" => "class CardsController < ApplicationController\n  def show = render(:show)\nend\n",
    "app/helpers/badge_helper.rb" => "module BadgeHelper\n  def badge(text) = \"badge:\#{text}\"\nend\n",
    "app/helpers/card_helper.rb" => "module CardHelper\n  def card(text) = \"card(\#{badge(text)})\"\nend\n",
    "app/views/cards/show.html.erb" => "<%= card(\"a\") %>\n"
  })
  %w[development test].each do |env|
    out, ok = sh(BASE, "bundle", "exec", "ruby", "-e", 'require "./config/environment"; ActiveRecord::Schema.verbose = false; load "db/schema.rb"', app: true, env: { "RAILS_ENV" => env })
    abort "the shop's copy does not boot:\n#{out}" unless ok
  end
  # An engine outside the app, as a gem is.
  write("#{WORK}/badge_engine", {
    "lib/badge_engine.rb" => "module BadgeEngine\n  class Engine < Rails::Engine\n    config.root = File.expand_path(\"..\", __dir__)\n  end\nend\n",
    "app/controllers/badge_engine/pages_controller.rb" => "module BadgeEngine\n  class PagesController < ActionController::Base\n    helper_method :badge\n\n    def show = render(:show)\n\n    private\n\n    def badge(text) = \"engine:\#{text}\"\n  end\nend\n"
  })
end

def files_of(one)
  one.fetch(:files).transform_values do |text|
    next text unless text == :engine

    File.read("#{BASE}/config/application.rb").sub("Bundler.require(*Rails.groups)\n") { "#{_1}require \"#{WORK}/badge_engine/lib/badge_engine\"\n" }
  end
end

# What the app gives for the case's expression, or how its test ends.
def result_of(dir, one)
  if one[:test]
    out, = sh(dir, "bundle", "exec", "ruby", "-Itest", one[:test], app: true)
    return [out[/\d+ runs, .*/] || out.lines.last(3).join, out[/(?:NameError|NoMethodError|Expected|undefined).*/]].compact.join(" | ")
  end
  code = <<~R
    require "./config/environment"
    Rails.application.eager_load!
    value = begin
      #{one[:run]}
    rescue Exception => e
      "raises \#{e.class}: \#{e.message.lines.first.to_s.strip}"
    end
    puts "=> \#{value.to_s.strip}"
  R
  out, = sh(dir, "bundle", "exec", "ruby", "-e", code, app: true)
  out[/^=> .*/] || out.lines.last(3).join
end

def replay(name, one)
  dir = "#{WORK}/run/#{name}"
  FileUtils.rm_rf(dir)
  FileUtils.mkdir_p(File.dirname(dir))
  system("cp", "-a", BASE, dir, exception: true)
  write(dir, files_of(one))
  before = result_of(dir, one)
  sigfactory = ["bundle", "exec", "ruby", "-I#{ROOT}/lib", "-r#{__dir__}/rule.rb", "#{ROOT}/exe/sigfactory"]
  compile = [*sigfactory, "checked", "tmp/compiled"]
  [[*sigfactory, "facts"], [*sigfactory, "rbs"], compile].each do |command|
    out, ok = sh(dir, *command)
    return "FAILED   #{name}: #{command.last(2).join(" ")}: #{out.lines.last(3).join}" unless ok
  end
  libraries = File.read("#{dir}/tmp/compiled/Steepfile")[/^library.*/m]
  File.write("#{dir}/Steepfile", "target :app do\n  signature \"sig\"\n  check \"app\", \"test\"\nend\n#{libraries}")
  list = File.read("#{dir}/sig/sigfactory/card_helper.rbs")[/implemented_by: (.*)\}/, 1]
  out, = sh(dir, "bundle", "exec", "ruby", "-I#{TYDY}/lib", "#{TYDY}/exe/tydy", "rename", one[:target] || "BadgeHelper#badge", "chip",
            "--templates", "tmp/compiled", "--write", "--compile", compile.shelljoin)
  rows = out.lines.filter_map { JSON.parse(_1) if _1.start_with?("{") }
  said = rows.filter_map { _1["result"] }.last || {}
  after = result_of(dir, one)
  verdict = said["verdict"] != "written" ? "refused" : (before == after ? "same" : "HOLE")
  why = rows.filter_map { _1.dig("blocker", "reason") }.first || said["reason"]&.lines&.first
  ["#{verdict.ljust(8)} #{name}: #{list ? "listed #{list}" : "no list"}", "before #{before}", "after  #{after}", why && "why    #{why.strip[0, 200]}"].compact.join("\n    ")
end

build_base
cases = eval(File.read("#{__dir__}/cases.rb"), binding, "cases.rb") #: Hash[Symbol, Hash[Symbol, untyped]]
queue = Queue.new
cases.each { |name, one| queue << [name, one] if ARGV.empty? || ARGV.include?(name.to_s) }
verdicts = Hash.new(0)
lock = Mutex.new
Array.new((ENV["JOBS"] || 4).to_i) do
  Thread.new do
    until queue.empty?
      name, one = begin
        queue.pop(true)
      rescue ThreadError
        break
      end
      text = replay(name, one)
      lock.synchronize do
        puts text
        $stdout.flush
        verdicts[text.split.first] += 1
      end
    end
  end
end.each(&:join)
puts verdicts.map { |verdict, count| "#{verdict} #{count}" }.join(", ")
