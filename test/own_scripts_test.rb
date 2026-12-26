# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/own_scripts"

# A script counts as one of its own only where nothing in the app may run it
# and it may run nothing of the app's.
class OwnScriptsTest < Minitest::Test
  APP = { "app/models/lamp.rb" => "class Lamp\n  LIMIT = 3\nend\n", "config/boot.rb" => "require \"bundler/setup\"\n" }.freeze
  BENCH = "#!/usr/bin/env ruby\nrequire \"json\"\nputs JSON.dump(times: 3)\n"

  def of(script, path: "bin/bench", app: {}, others: [])
    texts = APP.merge(app, path => script)
    Sigfactory::OwnScripts.of(texts, texts.transform_values { Prism.parse(_1).value }, others)
  end

  def test_a_script_that_names_nothing_of_the_app_runs_on_its_own
    assert_equal Set["bin/bench"], of(BENCH)
    assert_equal Set["bin/bench"], of(BENCH, app: { "test/lamp_test.rb" => "test(\"a bench of lamps\") { 1 }\n" })
    assert_equal Set["bin/bench"], of("#!/usr/bin/ruby\nputs [1].map { _1.send(:to_s) }\n")
  end

  # Each may run code of the app, or code that this does not see.
  def test_a_script_that_may_run_the_app_is_none
    ["require_relative \"../config/boot\"", "require \"./config/boot\"", "load \"app/models/lamp.rb\"", "load \"lamp.rb\"", "require ARGV.first", "load(*ARGV)",
     "system \"ruby config/boot.rb\"", "Dir[\"app/**/*.rb\"].each { load _1 }", "Pathname.new(\"app\").glob(\"*\")", "%w[a b].each(&method(:require))",
     "Kernel.send(ARGV[0], ARGV[1])", "send(:require, ARGV[1])", "eval File.read(ARGV[0])", "$LOAD_PATH << \"app\"", "$: << \"app\"", "puts __dir__", "puts __FILE__",
     "gem \"lamp\", path: \"..\"", "import ARGV[0]"].each do |line|
      assert_empty of("#!/usr/bin/env ruby\n#{line}\n"), line
    end
    assert_empty of("#!/usr/bin/env ruby -r./config/boot\nputs 1\n")
    assert_empty of("#!/bin/sh\nputs 1\n")
    assert_empty of(BENCH, path: "bin/bench.rb")
  end

  # `rails runner bin/bench` runs any script with the app, and no file has
  # to say so. A script that names nothing of the app changes none of it.
  def test_a_script_that_names_a_constant_of_the_app_is_none
    ["Lamp.const_set(%w[LIM IT].join, :late)", "puts Lamp::LIMIT", "::Lamp.freeze", "system(\"ruby\", \"-e\", \"Lamp.freeze\")", "puts `bin/rails runner 'Lamp.freeze'`",
     "Object.const_get(ARGV[0])", "\"lamp\".classify.constantize", "ObjectSpace.each_object(Class) { _1 }"].each do |line|
      assert_empty of("#!/usr/bin/env ruby\n#{line}\n"), line
    end
    # A word of a sentence is none, and neither is a constant of a library.
    ["puts \"Lamp count\"", "puts Net::Lamp.name", "puts \"The end. Lamp on\""].each do |line|
      assert_equal Set["bin/bench"], of("#!/usr/bin/env ruby\n#{line}\n"), line
    end
  end

  def test_a_script_may_spell_a_path_in_any_way
    ["require \"/srv/app/config/boot\"", "require \"./config/../config/boot\"", "Kernel.require File.join(ARGV[0], \"boot\")", "Object.send(:require, File.join(ARGV[0], \"boot\"))",
     "system(\"ruby\", \"-r./config/boot\", \"-e\", \"1\")", "system(\"ruby\", \"-e\", \"require('./config/boot')\")", "puts `ruby -r./config/boot -e 1`"].each do |line|
      assert_empty of("#!/usr/bin/env ruby\n#{line}\n"), line
    end
  end

  # The app may load the script as any other file.
  def test_a_script_that_the_app_names_is_none
    ["load \"bin/bench\"", "load Rails.root.join(\"bin\", \"bench\")", "load \"\#{root}/bench\"", "Dir[\"bin/*\"].each { load _1 }"].each do |line|
      assert_empty of(BENCH, app: { "config/environment.rb" => "#{line}\n" }), line
    end
    assert_empty of(BENCH, others: ["<% load \"bin/bench\" %>"])
    # A script that runs another may run the app through it.
    assert_empty of(BENCH, app: { "bin/all" => "#!/usr/bin/env ruby\nsystem \"bin/bench\"\n" })
  end
end
