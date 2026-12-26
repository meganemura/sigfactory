# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/workspace"

# Which files of an app run apart from it, so that they hold no code that may
# replace or call what the app defines.
class ToolFilesTest < Minitest::Test
  DEPLOY = {
    "Capfile" => "require 'capistrano/setup'\nload 'deploy/assets'\n",
    "config/deploy.rb" => "set :application, 'shop'\nafter(:publishing) { send(name) }\n",
    "lib/capistrano/sync.rb" => "namespace(:sync) { send(name) }\n"
  }.freeze #: Hash[String, String]

  def test_a_plain_gem_can_load_a_file_from_another_folder
    %w[vendor/cache/kit/lib extras support extensions].product(
      [%q{load "%s"}, %q{Kernel.load "./%s"}, %q{require_relative "../%s"}, %q{require "%s"}, %q{load File.join(root, "%s")}, %q{k = Kernel; k.load "%s"}, %q{send("lo" + "ad", "%s")}]
    ).each do |folder, loader|
      file = "#{folder}/price.rb"
      text = loader % file
      outside = { file => "load 'more/extra.rb'", "more/extra.rb" => "load '#{file}'", "test/unused.rb" => "raise" }
      assert_equal [file, "more/extra.rb"], Sigfactory::ToolFiles.loaded([text], outside).keys, text
      assert_equal [file, "more/extra.rb"], Sigfactory::ToolFiles.loaded([text.gsub("/", "//")], outside).keys, text
      assert_empty Sigfactory::ToolFiles.loaded(["YAML.load(data)"], outside)
    end
    Dir.mktmpdir do |root|
      path = "vendor/cache/kit/lib/price.rb"
      FileUtils.mkdir_p([File.join(root, "lib"), File.dirname(File.join(root, path))])
      File.write(File.join(root, "box.gemspec"), "")
      File.write(File.join(root, "lib/box.rb"), "class Box; def start = load '#{path}'; end")
      File.write(File.join(root, path), "class Box; def extra = put(7); end")
      project = Sigfactory::Workspace.new(root)
      assert_includes project.send(:left_out, ["lib/box.rb"]).keys, path
    end
  end

  def test_a_file_of_settings_is_no_code
    assert_equal [".npmrc"], apart(".npmrc" => "# wait a week\nmin-release-age=3\n\n[scope]\nregistry=https://npm.example/\n")
    # The Ruby that a Procfile hands to a program, as the texts hold it.
    assert_empty apart("config/jobs.yml" => "\n;Order.new.instance_eval { self.total = :odd }; Order.new(:odd);\n")
    assert_empty apart("bin/setup" => "name=send(which)\n")
    assert_empty apart("bin/setup" => "name=other\nreset!\n")
    assert_empty apart("lib/setup.rb" => "limit=3\n")
    assert_empty apart("script/reset" => "#!/usr/bin/env ruby\norder.total = order.count\n", "app/views/orders/show.html.ruby" => "@order.total = @order.count\n")
  end

  def test_a_gemfile_runs_before_the_app
    assert_equal ["Gemfile"], apart("Gemfile" => "source 'https://rubygems.org'\ngem 'rails'\nplatforms(:ruby_18, &block)\ndef old? = ENV.key?('OLD')\n")
    ["class Order; end", "module Shop; end", "at_exit { Order.first }", "Module.prepend(Late)", "eval(File.read('more'))", "TracePoint.new(:class) { }.enable",
     "def self.gem(name) = name", "class << self; end", "Thread.new { Order }", "[1].each(&method(:gem))", "$late = 1", "gem 'rails", "Kernel.send(:define_method, :x) { 1 }"].each do |line|
      assert_empty apart("Gemfile" => "gem 'rails'\n#{line}\n"), line
    end
  end

  def test_the_files_of_a_deploy_tool_run_apart
    assert_equal DEPLOY.keys, apart(DEPLOY)
    assert_equal DEPLOY.keys, apart(DEPLOY.merge("lib/version.rb" => "# Capistrano 2 users link it\nVERSION = 1\n"))
  end

  def test_a_deploy_file_that_the_app_may_run_counts
    ["load Rails.root.join('config/deploy.rb')", "require 'capistrano/sync'", "Dir['lib/**/*.rb'].each { require _1 }", "Dir[\"\#{root}/*.rb\"].each { load _1 }",
     "Dir.glob(File.join(root, 'lib', '**', '*.rb')) { load _1 }", "Dir.glob('*.rb', base: 'config').each(&method(:load))", "require_relative '../../lib/capistrano/sync'",
     "Rails.root.join('config').children.each { load _1 }", "Rails.root.join('config').glob('*.rb') { load _1 }", "Dir.each_child(Rails.root.join('config')) { load \"config/\#{_1}\" }",
     "load path", "load \"config/\#{name}.rb\"", "path = File.join('config', 'deploy.rb'); load path", "LATE = 'config/' + 'deploy.rb'; load LATE", "Kernel.send(:load, path)", "send(:require, path)",
     "instance_eval(File.read(Rails.root.join('config', 'deploy.rb')))", "eval(IO.read(path))", "Rake::FileList['config/*.rb'].each { import _1 }", "require_all 'lib'", "require_all Rails.root.join('config')"].each do |line|
      assert_empty apart(DEPLOY.merge("config/initializers/late.rb" => "#{line}\n")), line
    end
    ["Dir[Rails.root.join('spec/support/**/*.rb')].each { require _1 }", "Dir[\"\#{Rails.root}/lib/rails_ext/*\"].each { require \"rails_ext/\#{File.basename(_1)}\" }", "load Gem.bin_path('puma', 'puma')",
     "load File.join('db/migrate', File.basename(__FILE__, '_spec.rb') + '.rb')", "YAML.load(text)", "params.require(:deploy)", "reload; load", "names = Dir['db/seeds/*.rb'].sort; names.each { load _1 }"].each do |line|
      assert_equal DEPLOY.keys, apart(DEPLOY.merge("spec/rails_helper.rb" => "#{line}\n")), line
    end
    assert_empty apart(DEPLOY.merge("config/deploy.rb" => "require_relative 'environment'\nrequire './config/environment'\n"))
    assert_empty apart(DEPLOY.merge("lib/capistrano/sync.rb" => "module Capistrano\n  module Sync\n  end\nend\n"))
  end

  def test_a_documented_example_runs_apart_until_a_text_names_it
    example = { "doc/examples/backup.rb" => "Backup::Model.new(:shop) { send(name) }\n" }
    assert_equal example.keys, apart(example)
    assert_empty apart(example.merge("lib/tasks/backup.rake" => "load 'doc/examples/backup.rb'\n"))
    assert_empty apart(example.merge("lib/tasks/backup.rake" => "Dir['doc/examples/*'].each { load _1 }\n"))
  end

  # A folder that anything of the app is given may be loaded from: the texts
  # that name it are asked, and not which method they give it to.
  def test_a_folder_that_a_text_of_the_app_names_counts
    example = { "docs/late/patch.rb" => "Order.define_method(:total) { 1 }\n" }
    ["config.autoload_paths << Rails.root.join('docs', 'late')", "config.eager_load_paths += %W[\#{config.root}/docs/late]", "config.paths['config/initializers'] << 'docs/late'", "loader.push_dir(root.join('docs'))",
     "Rake.add_rakelib 'docs/late'", "autoload :Patch, File.join(__dir__, '..', 'docs', 'late', 'patch')", "require_dependency Rails.root.join('docs', 'late', 'patch').to_s", "prepend_view_path 'docs'",
     "Dir['lib/ext/*.rb'].each { require _1 }\nload ENV.fetch('PATCH')", "def go(path) = load(path)\nDir['lib/ext/*.rb'].each { |path| go(path) }"].each { |line| assert_empty apart(example.merge("config/initializers/late.rb" => "#{line}\n")), line }
    ["link_to 'Docs', 'https://shop.example/docs/late'", "# see docs/late", "puts 'see /docs/ for more'", "save('docs/images')", "save(root.join('docs', 'images', name))", "config.default_formatter = 'docs'", "Dir['lib/ext/*.rb'].each { |path| require path }", "Dir['lib/ext/*.rb'].sort.each { load it }"].each { |line| assert_equal example.keys, apart(example.merge("config/initializers/late.rb" => "#{line}\n")), line }
    assert_empty Sigfactory::ToolFiles.of(example, commands: ["#!/bin/sh\nfor f in docs/late/*.rb; do bin/rails runner \"$f\"; done\n"])
    assert_equal example.keys, Sigfactory::ToolFiles.of(example, commands: ["#!/bin/sh\necho mkdocs/late\n"]).to_a
    assert_equal DEPLOY.keys, apart(DEPLOY.merge("Rakefile" => "gem 'capistrano'\ntask 'deploy'\n"))
    assert_empty apart(DEPLOY.merge("Rakefile" => "Rake.add_rakelib(File.join('lib', 'capistrano'))\n"))
    assert_empty apart(DEPLOY.merge("lib/capistrano/sync.rb" => "Capistrano::Sync = Module.new\n"))
  end

  # Any tool may run a file by a line that no reader of Ruby reads. One that
  # is run to use the app names a constant of the app.
  def test_a_file_that_names_a_constant_of_the_app_counts
    app = { "app/models/order.rb" => "module Shop\nend\nclass Order\nend\nRates = Struct.new(:a)\n" }
    ["Shop::Order.new.mark(1)", "def go = Order.new.mark(1)", "run 'Order.new.mark(1)'", "sh 'bin/mark Order now'", "run 'Order if late'", "run 'Order now.\#{go}'", "find(:Order)", "Rates.new(1)", "<% Order.new.mark(1) %>"].each do |text|
      ["docs/late/first.rb", "cleanup", "lib/capistrano/first.rb"].each { |path| assert_empty apart(app.merge(path => "#{text}\n")), "#{path} #{text}" }
    end
    ["# Order.new.mark(1)\nrun(1)", "Backup::Model.new(:backup) { send(name) }", "BigOrder.new", "set :application, 'the order'", "desc 'Order the files again'"].each do |text|
      ["docs/late/first.rb", "cleanup", "lib/capistrano/first.rb"].each { |path| assert_equal [path], apart(app.merge(path => "#{text}\n")), "#{path} #{text}" }
    end
    # A constant of a module is reached by the module's name, and a computed
    # name may be any.
    nested = { "app/models/order.rb" => "module Shop\n  class Order\n  end\nend\n" }
    assert_equal ["cleanup"], apart(nested.merge("cleanup" => "Order.new.mark(1)\n"))
    assert_equal ["cleanup"], apart("app/models/more.rb" => "base.class_eval { const_set(:TYPES, [Order]) }\n", "cleanup" => "Order.new.mark(1)\n")
    ["class Order::Line\nend", "module Shop\n  class ::Order\n  end\nend", "module Shop\n  ::Order = 1\nend", "Object.const_set(:Order, Class.new)", "Object.send(:const_set, 'Order', Class.new)", "Order, Line = made", "Order ||= 1", "if late\n  class Order\n  end\nend"].each { |text| assert_empty apart("app/models/more.rb" => "#{text}\n", "cleanup" => "Order.new.mark(1)\n"), text }
    # The name in lower case, as a factory and Active Support take it.
    lower = { "app/models/order.rb" => "class Order\nend\nclass LineItem\nend\nclass Category\nend\n" }
    [":order.to_s.classify.constantize.new.mark(1)", "create(:line_item)", "'line_items'.classify", "find(:categories)", "find('order/late')", "%w[order].each { go(_1) }"].each do |text|
      ["docs/late/first.rb", "cleanup"].each { |path| assert_empty apart(lower.merge(path => "#{text}\n")), "#{path} #{text}" }
      ["config/deploy.rb", "docs/capistrano/deploy.rb"].each { |path| assert_equal [path], apart(lower.merge(path => "#{text}\n")), "#{path} #{text}" }
    end
    [":border", "'an order, late'", "order(1)", "'the_order'"].each { |text| assert_equal ["cleanup"], apart(lower.merge("cleanup" => "#{text}\n")), text }
    # The file that counts names the folder of the others, as any text does.
    files = { "docs/late/first.rb" => "Order.new\n", "docs/late/second.rb" => "run(1)\n" }
    assert_equal ["docs/late/second.rb"], apart(app.merge(files))
    assert_empty apart(app.merge(files, "docs/late/first.rb" => "Order.new\nload \"docs/late/#{name}.rb\"\n"))
  end

  # A shell script gives the texts only the Ruby in it, and names the folder
  # all the same.
  def test_a_shell_script_of_the_app_names_a_folder
    apart = lambda do |script|
      Dir.mktmpdir do |root|
        { "docs/late/patch.rb" => "Order.define_method(:total) { 1 }\n", "bin/examples" => script }.each do |path, text|
          FileUtils.mkdir_p(File.join(root, File.dirname(path)))
          File.write(File.join(root, path), text)
        end
        Sigfactory::Workspace.new(root).tool_files.to_a
      end
    end
    assert_empty apart.("#!/bin/sh\nfor f in docs/late/*.rb; do bin/rails runner \"$f\"; done\n")
    assert_empty apart.("#!/bin/sh\nls docs/late | xargs -n 1 bin/run\n")
    assert_equal ["docs/late/patch.rb"], apart.("#!/bin/sh\n# reads docs/late\nbin/rails runner \"Order.count\"\n")
  end

  def test_a_tool_that_starts_the_app_by_another_file_runs_beside_it
    started = { "lib/started.rb" => "require_relative '../config/environment'\n", "lib/twice.rb" => "require 'started'\n", "lib/quiet.rb" => "require 'json'\n" }
    ["require_relative 'lib/started'", "require './lib/twice'", "Dir['lib/*.rb'].each { require _1 }"].each { |line| assert_empty apart(started.merge("Thorfile" => "#{line}\n")), line }
    assert_equal ["Thorfile"], apart(started.merge("Thorfile" => "require './lib/quiet'\n"))
  end

  def test_a_file_at_the_root_that_another_tool_reads_counts_once_a_text_names_it
    files = { "Aptfile" => "graphviz\nlibvips\n", "Steepfile" => "target(:app) { check 'app' }\n" }
    assert_equal files.keys, apart(files)
    assert_equal files.keys, apart(files.merge("bin/setup" => "# reads the Aptfile\nputs 1\n"))
    assert_equal %w[Steepfile], apart(files.merge("bin/setup" => "load 'Aptfile'\n"))
    assert_equal %w[Aptfile], apart(files.merge("lib/check.rb" => "Object.class_eval(Rails.root.join('Steepfile').read)\n"))
    assert_empty apart(files.merge("lib/check.rb" => "Dir['*'].each { load _1 }\n"))
    assert_empty apart("Rakefile" => "task(:go) { send(name) }\n", ".irbrc" => "send(name)\n", "perf.rb" => "send(name)\n", "config.ru" => "run Shop\n", "tidy" => "#!/usr/bin/env ruby\nsend(name)\n")
    assert_empty apart("Guardfile" => "require './config/environment'\n")
  end

  def test_a_gem_of_the_lock_under_vendor_is_no_text_of_the_app
    files = { "vendor/gems/pack-1.0/lib/pack.rb" => "send(name)\n", "vendor/late.rb" => "send(name)\n", "engines/pay/lib/pay.rb" => "send(name)\n" }
    lock = "PATH\n  remote: vendor/gems/pack-1.0\n  specs:\n    pack (1.0)\n\nPATH\n  remote: engines/pay\n  specs:\n    pay (1.0)\n"
    assert_equal files.keys.first(1), Sigfactory::ToolFiles.of(files, lock:).to_a
    assert_empty Sigfactory::ToolFiles.of(files, lock: "GEM\n  remote: vendor/gems/pack-1.0\n")
  end

  private

  def apart(texts) = Sigfactory::ToolFiles.of(texts).to_a.sort_by { texts.keys.index(_1) }
end
