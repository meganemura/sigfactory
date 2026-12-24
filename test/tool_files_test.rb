# frozen_string_literal: true

require "test_helper"

# Which files of an app run apart from it, so that they hold no code that may
# replace or call what the app defines.
class ToolFilesTest < Minitest::Test
  DEPLOY = {
    "Capfile" => "require 'capistrano/setup'\nload 'deploy/assets'\n",
    "config/deploy.rb" => "set :application, 'shop'\nafter(:publishing) { send(name) }\n",
    "lib/capistrano/sync.rb" => "namespace(:sync) { send(name) }\n"
  }.freeze #: Hash[String, String]

  def test_a_file_of_settings_is_no_code
    assert_equal [".npmrc"], apart(".npmrc" => "# wait a week\nmin-release-age=3\n\n[scope]\nregistry=https://npm.example/\n")
    assert_empty apart("bin/setup" => "name=send(which)\n")
    assert_empty apart("bin/setup" => "name=other\nreset!\n")
    assert_empty apart("lib/setup.rb" => "limit=3\n")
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
