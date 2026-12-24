# frozen_string_literal: true

# Asks ToolFiles which files it takes for ones that never run beside the app, where another file of
# the app runs them all the same. Each line is one way to run docs/late/patch.rb (or the file named).
# `counted` is right. Run with `ruby -I<checkout>/lib tool_files.rb`.
require "prism"
require "set"
require "sigfactory/tool_files"

LATE = { "docs/late/patch.rb" => "class Order\n  def total = 1\nend\n" }.freeze
RUNS = {
  "an autoload with a joined path" => ["config/application.rb", 'autoload :Patch, File.join(__dir__, "..", "docs", "late", "patch")'],
  "require_dependency" => ["config/initializers/a.rb", 'require_dependency Rails.root.join("docs", "late", "patch").to_s'],
  "an autoload path" => ["config/application.rb", 'config.autoload_paths << Rails.root.join("docs", "late")'],
  "an autoload path, spelled" => ["config/application.rb", 'config.autoload_paths += %W[#{config.root}/docs/late]'],
  "an eager load path" => ["config/application.rb", 'config.eager_load_paths << root.join("docs/late")'],
  "a path of Rails" => ["config/application.rb", 'config.paths.add "docs/late", eager_load: true'],
  "the initializers' path" => ["config/application.rb", 'config.paths["config/initializers"] << "docs/late"'],
  "an autoloader of its own" => ["config/initializers/a.rb", 'Zeitwerk::Loader.new.tap { |loader| loader.push_dir(Rails.root.join("docs/late")) }.setup'],
  "the main autoloader" => ["config/initializers/a.rb", 'Rails.autoloaders.main.push_dir(Rails.root.join("docs/late"))'],
  "a folder of Rake's" => ["Rakefile", 'Rake.add_rakelib "docs/late"', { "docs/late/patch.rake" => LATE.values.first }],
  "a Rakefile of Rake's" => ["Rakefile", 'Rake.load_rakefile(File.join("docs", "late", "patch.rake"))', { "docs/late/patch.rake" => LATE.values.first }],
  "a compiled file" => ["config/initializers/a.rb", 'RubyVM::InstructionSequence.compile_file(Rails.root.join("docs", "late", "patch.rb").to_s).eval'],
  "a list beside a name of the environment" => ["config/initializers/a.rb", "Dir[\"lib/ext/*.rb\"].each { require _1 }\nload ENV.fetch(\"PATCH\")"],
  "a list beside a setting" => ["config/initializers/a.rb", "Dir[\"lib/ext/*.rb\"].each { require _1 }\nload Rails.configuration.x.patch.to_s"],
  "a folder's name in a setting" => ["config/initializers/a.rb", 'Dir[File.join(Rails.configuration.x.folder.to_s, "*.rb")].each { load _1 }'],
  "a view path" => ["app/controllers/application_controller.rb", "class ApplicationController < ActionController::Base\n  prepend_view_path Rails.root.join(\"docs\")\nend", { "docs/late/show.html.erb" => "<% Order.new.total = 1 %>" }],
  "a view path of Rails" => ["config/application.rb", 'config.paths["app/views"] << "docs"', { "docs/late/show.html.erb" => "<% Order.new.total = 1 %>" }],
  "a rendered file" => ["app/controllers/late_controller.rb", 'class LateController < ActionController::Base; def show = render(file: Rails.root.join("docs", "late", "show.html.erb")); end', { "docs/late/show.html.erb" => "<% Order.new.total = 1 %>" }],
  "a rendered inline text" => ["app/controllers/late_controller.rb", 'class LateController < ActionController::Base; def show = render(inline: Rails.root.join("docs", "late", "show.html.erb").read); end', { "docs/late/show.html.erb" => "<% Order.new.total = 1 %>" }],
  "ERB of a file" => ["app/models/late.rb", 'class Late; def show(b) = ERB.new(Rails.root.join("docs", "late", "show.html.erb").read).result(b); end', { "docs/late/show.html.erb" => "<% Order.new.total = 1 %>" }],
  "a file of factories" => ["config/initializers/a.rb", 'FactoryBot.definition_file_paths = [Rails.root.join("docs/late")]'],
  "a require in a Gemfile" => ["Gemfile", 'require_relative "docs/late/patch"'],
  "a load path" => ["config/boot.rb", "$LOAD_PATH.unshift File.expand_path(\"../docs/late\", __dir__)\nrequire \"patch\""],
  "a list of folders" => ["config/initializers/a.rb", '%w[lib docs].each { |name| Dir["#{name}/**/*.rb"].each { load File.expand_path(_1) } }'],
  "a list written as an array" => ["config/initializers/a.rb", 'Dir.glob(["docs/late/*.rb"]).each { load File.expand_path(_1) }'],
  "a list in braces" => ["config/initializers/a.rb", 'Dir.glob("{lib,docs}/**/*.rb").each { load File.expand_path(_1) }'],
  "a list that Find gives" => ["config/initializers/a.rb", 'Find.find("docs") { |path| load path if path.end_with?(".rb") }'],
  "a thread that loads" => ["app/jobs/late_job.rb", 'class LateJob < ApplicationJob; def perform(name) = load("docs/#{name}.rb"); end'],
  "a path in YAML" => ["config/initializers/a.rb", 'Rails.application.config_for(:patches).each { |name| require Rails.root.join(name) }'],
  "a folder of a mounted docs app" => ["config/routes.rb", 'Rails.application.routes.draw { mount Rack::Builder.parse_file("docs/late/config.ru") => "/docs" }', { "docs/late/config.ru" => "Order.define_method(:total) { 1 }\nrun Order\n" }],
  "a file of Rake at the root that another one starts" => ["lib/started.rb", 'require_relative "../config/environment"', { "Thorfile" => "require_relative \"lib/started\"\nOrder.new.total = 1\n" }],
  "a file of Thor that loads the test helper" => ["test/test_helper.rb", 'require_relative "../config/environment"', { "Guardfile" => "require \"./test/test_helper\"\nOrder.new.total = 1\n" }],
  "a file of documentation that starts the app by another one" => ["lib/started.rb", 'require_relative "../config/environment"', { "docs/late/run.rb" => "require_relative \"../../lib/started\"\nOrder.new.total = 1\n" }],
  "a file of documentation that a runner runs" => ["bin/examples", "#!/bin/sh\nfor f in docs/late/*.rb; do bin/rails runner \"$f\"; done"],
  "a file of documentation that a workflow runs" => [".github/workflows/ci.yml", "      - run: bin/rails runner docs/late/patch.rb"],
  "settings that are Ruby, run by a runner" => ["bin/runs", "#!/bin/sh\nbin/rails runner script/reset", { "script/reset" => "#!/usr/bin/env ruby\n# Sets the total back\nOrder.total = Order.first.lines\n" }],
  "a template that is settings" => ["app/models/a.rb", "A = 1", { "app/views/orders/show.html.ruby" => "@order.total = @order.count\n" }],
  "a template of Jbuilder that is settings" => ["app/models/a.rb", "A = 1", { "app/views/orders/show.json.jbuilder" => "@order.total = params.keys\n" }],
  "a constant of Capistrano made without a class line" => ["config/application.rb", 'config.autoload_lib(ignore: %w[assets tasks])', { "lib/capistrano/late.rb" => "Capistrano::Late = Struct.new(:name) do\n  def go = Order.new.total = 1\nend\n" }],
  "a file of lib/capistrano that autoload_lib loads" => ["config/application.rb", 'config.autoload_lib(ignore: %w[assets tasks])', { "lib/capistrano/orders.rb" => "Capistrano::Orders = Module.new\nOrder.define_method(:total) { 1 }\n" }],
}.freeze
if $PROGRAM_NAME == __FILE__
  RUNS.each do |name, (path, text, files)|
    files ||= LATE
    texts = files.merge(path => "#{text}\n")
    apart = Sigfactory::ToolFiles.of(texts)
    puts "#{(files.keys & apart.to_a).empty? ? "counted" : "APART  "} #{name}"
  end
end
