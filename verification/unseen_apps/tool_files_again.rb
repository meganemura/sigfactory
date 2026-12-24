# frozen_string_literal: true

# More ways by which a process of the app runs a file that ToolFiles leaves out, after it learned to
# look for the folder's name. A file that holds no Ruby is handed on as Workspace does, by COMMANDS.
# `counted` is right. Run with `ruby -I<checkout>/lib tool_files_again.rb`.
require "sigfactory"

LATE = { "docs/late/patch.rb" => "Order.new.mark(1)\n" }.freeze
SYNC = { "lib/capistrano/pack_sync.rb" => "class PackSync\n  def go = Order.new.mark(1)\nend\n" }.freeze
RUNS = {
  "right, nothing names it" => ["config/initializers/a.rb", "A = 1"],
  "a list of folders below lib as autoload paths" => ["config/application.rb", 'config.autoload_paths += Dir["#{config.root}/lib/**/"]', SYNC],
  "a list of folders below lib as eager load paths" => ["config/application.rb", 'config.eager_load_paths += Dir[Rails.root.join("lib", "{*/}")]', SYNC],
  "a glob of folders, by Pathname" => ["config/application.rb", 'config.autoload_paths += root.glob("lib/*").select(&:directory?)', SYNC],
  "a list of folders as autoload paths" => ["config/application.rb", 'config.autoload_paths += Dir[root.join("*/late").to_s]'],
  "a folder's name in YAML" => ["config/paths.yml", "autoload:\n  - docs\n"],
  "a folder's path in YAML" => ["config/paths.yml", "autoload:\n  - docs/late\n"],
  "a shell file that goes into the folder" => ["bin/examples", "#!/bin/sh\ncd docs\nfor f in late/*.rb; do ../bin/rails runner \"$f\"; done\n"],
  "a shell file with the folder in a variable" => ["bin/examples", "#!/bin/sh\ndir=docs\nbin/rails runner \"$dir/late/$1.rb\"\n"],
  "a shell line of Rake with a list" => ["Rakefile", 'task(:examples) { sh "for f in docs/late/*.rb; do bin/rails runner $f; done" }'],
  "a shell line with a name put in" => ["lib/tasks/a.rake", 'task(:example) { |_, args| system("bin/rails runner docs/late/#{args[:name]}.rb") }'],
  "a shell line in backticks" => ["lib/tasks/a.rake", 'task(:example) { |_, args| `bin/rails runner docs/late/#{args[:name]}.rb` }'],
  "a shell line in parts" => ["lib/tasks/a.rake", 'task(:example) { system("bin/rails", "runner", *Dir["docs/late/*.rb"]) }'],
  "a workflow with a list" => [".github/workflows/ci.yml", "      - run: for f in docs/late/*.rb; do bin/rails runner $f; done\n"],
  "a script of package.json" => ["package.json", '{ "scripts": { "examples": "bin/rails runner docs/late/patch.rb" } }'],
  "a Dockerfile" => ["Dockerfile", "RUN bin/rails runner docs/late/patch.rb\n"],
  "a line of .rspec" => [".rspec", "--require ./docs/late/patch\n"],
  "a pattern of .rspec" => [".rspec", "--pattern docs/**/*.rb\n"],
  "a justfile" => ["justfile", "examples:\n  bin/rails runner docs/late/patch.rb\n"],
  "a script file" => ["script/examples.sh", "bin/rails runner docs/late/patch.rb\n"],
  "a symbol" => ["config/application.rb", 'config.autoload_paths << root.join(:docs.to_s, "late")'],
  "a folder in a heredoc list" => ["config/application.rb", "FOLDERS = <<~TEXT.split\n  docs\n  lib\nTEXT\nconfig.autoload_paths += FOLDERS.map { root.join(_1) }"],
  "a folder in a string of words" => ["config/application.rb", 'config.autoload_paths += "lib docs".split.map { root.join(_1) }'],
  "a folder in a word list" => ["config/application.rb", 'config.autoload_paths += %w[lib docs].map { root.join(_1) }'],
  "a folder below the app's" => ["config/application.rb", 'config.autoload_paths << root.join("app/../docs/late")'],
  "a link" => ["config/application.rb", 'File.symlink(root.join("doc" + "s"), root.join("app/docs"))'],
  "a file at the root that a shell file runs" => ["bin/resets", "#!/bin/sh\nbin/rails runner cleanup\n", { "cleanup" => "Order.new.mark(1)\n" }],
  "a file at the root that a task runs" => ["lib/tasks/a.rake", 'task(:reset) { sh "bin/rails runner cleanup" }', { "cleanup" => "Order.new.mark(1)\n" }],
  "a file at the root in a word list" => ["lib/tasks/a.rake", 'task(reset: :environment) { %w[cleanup].each { |name| load name } }', { "cleanup" => "Order.new.mark(1)\n" }],
  "a file at the root through YAML" => ["config/schedule.yml", "reset: bin/rails runner ./cleanup\n", { "cleanup" => "Order.new.mark(1)\n" }],
  "a file at the root that joins its helper" => ["spec/rails_helper.rb", 'require File.expand_path("../config/environment", __dir__)', { "Guardfile" => "require File.join(Dir.pwd, \"spec\", \"rails_helper\")\nOrder.new.mark(1)\n" }],
  "a file at the root that finds its helper by a load path" => ["spec/rails_helper.rb", 'require File.expand_path("../config/environment", __dir__)', { "Guardfile" => "$LOAD_PATH << \"spec\"\nrequire \"rails_helper\"\nOrder.new.mark(1)\n" }],
  "a file at the root whose helper is in a list" => ["spec/rails_helper.rb", 'require File.expand_path("../config/environment", __dir__)', { "Guardfile" => "Dir[\"spec/*_helper.rb\"].each { require File.expand_path(_1) }\nOrder.new.mark(1)\n" }],
  "a file at the root that starts the app by its rack file" => ["config.ru", "require_relative \"config/environment\"\nrun Shop::Application", { "Thorfile" => "require \"rack\"\nAPP = Rack::Builder.parse_file(\"config.ru\")\nOrder.new.mark(1)\n" }],
  "a file at the root that starts the app by its Rakefile" => ["Rakefile", "require_relative \"config/application\"\nRails.application.load_tasks", { "Thorfile" => "require \"rake\"\nRake.application.load_rakefile\nRake::Task[\"environment\"].invoke\nOrder.new.mark(1)\n" }],
}.freeze
RUNS.each do |name, (path, text, files)|
  files ||= LATE
  ruby = path.match?(/\.(?:rb|rake|ru)\z|\ARakefile\z/)
  texts = ruby ? files.merge(path => "#{text}\n") : files
  # The app defines what the files name.
  texts = texts.merge("app/models/order.rb" => "class Order\n  def mark(given) = given.to_s\nend\n")
  commands = !ruby && path.match?(Sigfactory::ToolFiles::COMMANDS) ? [text] : []
  apart = Sigfactory::ToolFiles.of(texts, commands:)
  puts "#{(files.keys & apart.to_a).empty? ? "counted" : "APART  "} #{name}"
end
