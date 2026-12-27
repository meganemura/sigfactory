# frozen_string_literal: true

require "test_helper"

# The loads of a list of files (ListedLoads) held against the files that are
# there: every one is a text, or the load may run anything.
class ListedLoadsShopTest < Minitest::Test
  ENGINE = "lib/tally/engine.rb"
  TASK = "lib/tally/tasks/count.rake"

  def engine(list) = "module Tally\n  class Engine < ::Rails::Engine\n    rake_tasks do\n      #{list}.each { |file| load file }\n    end\n  end\nend\n"

  # The files that the load runs, with the texts the workspace has.
  def loads(files, texts = files.keys, list: 'Dir[File.join(__dir__, "tasks/**/*.rake")]')
    Dir.mktmpdir do |dir|
      root = File.join(dir, "app0")
      files.merge(ENGINE => engine(list)).each { |path, text| Probe.write(root, path, text) }
      yield root if block_given?
      Sigfactory::Workspace.new(root).send(:listed_loads, (texts + [ENGINE]).to_h { [_1, File.read(File.join(root, _1))] }).values.flat_map { _2.values }
    end
  end

  def test_every_file_of_the_list_is_a_text
    more = { TASK => "task(:count)\n", "lib/tally/tasks/late/more.rake" => "task(:more)\n" }
    assert_equal [more.keys], loads(more)
    assert_empty loads(more, [TASK])
    assert_empty loads({ "lib/count.rake" => "" })
    assert_empty loads({ "tmp/count.rake" => "" }, list: 'Dir[Rails.root.join("tmp/*.rake")]')
    assert_empty(loads(more, more.keys + ["lib/tally/tasks/linked.rake"]) { |root| File.symlink("count.rake", "#{root}/lib/tally/tasks/linked.rake") })
    assert_empty(loads(more, more.keys) { |root| File.symlink("count.rake", "#{root}/lib/tally/tasks/linked.rake") })
  end

  def test_a_booted_app_keeps_its_types_beside_such_a_load
    Shop.require!(self)
    Dir.mktmpdir do |top|
      dir = File.join(top, "shop")
      FileUtils.mkdir_p(dir)
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      { "app/models/greets.rb" => "class Greets\n  def greeting = \"Dear\"\n  def number = 7\nend\n", TASK => "task(:count) { puts 1 }\n",
        ENGINE => engine('Dir[File.join(__dir__, "tasks/", "**/*.rake")]') }.each { |path, text| Probe.write(dir, path, text) }
      assert_equal %w[::String ::Integer], types(dir)
      # A `load` that a module holds itself is another method, and one of the
      # engine's own takes the call. What that one runs lies outside the app,
      # which changes no type (ClosedWorld::OUTSIDE).
      Probe.write(dir, "app/models/shelf.rb", "module Shelf\n  class << self\n    def load = 1\n  end\nend\n")
      assert_equal %w[::String ::Integer], types(dir)
      Probe.write(dir, "app/models/shelf.rb", "module Tally\n  class Engine\n    def load(_file) = super(ENV[\"LATE\"])\n  end\nend\n")
      assert_equal %w[::String ::Integer], types(dir)
      File.delete(File.join(dir, "app/models/shelf.rb"))
      # A file of the list is read as any other text.
      Probe.write(dir, "lib/tally/tasks/late.rake", "class Greets\n  def greeting = 7\nend\n")
      assert_equal [nil, "::Integer"], types(dir)
      # So is it where the text does not say which files the load runs.
      Probe.write(dir, ENGINE, engine('Dir["#{ENV["TALLY"]}/*.rake"]'))
      assert_equal [nil, "::Integer"], types(dir)
      # Code that the app writes into a string may be what the load runs.
      Probe.write(dir, "app/models/writer.rb", "class Writer\n  def write(path) = File.write(path, \"class Greets\n  def number = \#{path}\nend\n\")\nend\n")
      assert_equal [nil, nil], types(dir)
    end
  end

  def types(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    rows = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").select { _1["owner"] == "::Greets" }
    %w[greeting number].map { |name| rows.find { _1["name"] == name }&.fetch("type") }
  end
end
