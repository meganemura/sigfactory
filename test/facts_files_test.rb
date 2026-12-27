# frozen_string_literal: true

require_relative "test_helper"
require "hegel"

# How the facts lie in files.
class FactsFilesTest < Minitest::Test
  include Hegel::Syntax::Methods

  Files = Sigfactory::FactsFiles
  FACTS = Sigfactory::Workspace::FACTS

  # A copy of the shop's facts alone, to change.
  def in_facts
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, ".sigfactory"))
      Shop::Collection.keep(File.join(Shop.dir, ".sigfactory"), File.join(dir, ".sigfactory"))
      yield Sigfactory::Workspace.new(dir), File.join(dir, ".sigfactory")
    end
  end

  def test_the_files_give_back_the_facts_they_were_made_from
    in_facts { |workspace, _| assert_equal Shop.facts, workspace.facts }
    app, gems = Files.split(JSON.parse(Shop.facts.to_json))
    assert_equal JSON.parse(Shop.facts.to_json), Files.join(app, gems.values.shuffle)
    assert_includes gems.keys, "activerecord"
    assert_empty app.fetch("bodies")
  end

  def test_a_second_read_rechecks_the_app_and_every_gem_even_with_the_same_size_and_time
    in_facts do |workspace, folder|
      snapshot = Sigfactory::Facts::Snapshot.new
      original = workspace.facts(snapshot)
      refute_nil original
      assert_same original, workspace.facts(snapshot)

      app = File.join(folder, "facts.json")
      gem = File.join(folder, "facts/rack.json")
      [app, gem].each do |path|
        text = File.binread(path)
        time = File.mtime(path)
        File.binwrite(path, "!" + text.byteslice(1..))
        File.utime(time, time, path)
        assert_nil workspace.facts(snapshot)
        File.binwrite(path, text)
        assert_equal original, workspace.facts(snapshot)
      end
      File.rename(gem, "#{gem}.missing")
      assert_nil workspace.facts(snapshot)
    end
  end

  def test_a_row_of_no_gem_stays_with_the_app
    app, gems = Files.split("patches" => [{ "name" => "Integer", "library" => nil }, { "name" => "Odd", "library" => "../odd" }, { "name" => "Rack", "library" => "rack" }], "bodies" => nil)
    assert_equal({ "patches" => [{ "name" => "Integer", "library" => nil }, { "name" => "Odd", "library" => "../odd" }], "bodies" => nil, "gems" => ["rack"] }, app)
    assert_equal({ "rack" => { "gem" => "rack", "version" => nil, "patches" => [{ "name" => "Rack" }] } }, gems)
  end

  # Without the list, the rows of every gem would be missing in silence.
  def test_facts_that_name_no_list_of_gems_are_refused
    [:drop, nil, false].each do |value|
      in_facts do |_, folder|
        path = File.join(folder, "facts.json")
        app = JSON.parse(File.read(path))
        value == :drop ? app.delete("gems") : app["gems"] = value
        File.write(path, JSON.generate(app))
        error = assert_raises(Sigfactory::Facts::Invalid) { Sigfactory::Facts.load(path) }
        assert_match(/gems/, error.message)
      end
    end
  end

  # An update that leaves a method as it was leaves its row as it was.
  def test_the_version_of_a_gem_is_written_once
    body = { "gem" => "rack", "version" => "3.1", "path" => "lib/rack.rb", "key" => "Rack#call@0", "digest" => "d" }
    _, old = Files.split("bodies" => [body])
    _, new = Files.split("bodies" => [body.merge("version" => "3.2")])
    assert_equal old["rack"].except("version"), new["rack"].except("version")
    assert_equal %w[3.1 3.2], [old, new].map { _1["rack"]["version"] }
  end

  def test_the_text_of_any_value_reads_back
    Hegel.test do |tc|
      leaf = one_of(text, integers, booleans, just(nil))
      rows = tc.draw(arrays(hashes(text, arrays(leaf))))
      value = { "rows" => rows }
      assert_equal value, JSON.parse(Files.text(value))
    end
  end

  def test_a_gem_that_gives_nothing_now_leaves_no_file
    in_facts do |workspace, folder|
      facts = workspace.facts
      rackless = facts.with(outside: facts.outside.reject { _1.library == "rack" }, typed_methods: facts.typed_methods.reject { _1.gem == "rack" }, bodies: facts.bodies.reject { _1.gem == "rack" }, patches: facts.patches.reject { _1.library == "rack" })
      assert File.file?(File.join(folder, "facts/rack.json"))
      workspace.write_facts(rackless)
      refute File.exist?(File.join(folder, "facts/rack.json"))
      assert_equal rackless, workspace.facts
    end
  end

  def test_the_same_facts_write_nothing
    in_facts do |workspace, folder|
      File.write(File.join(folder, ".gitignore"), "# the app's own\n")
      paths = Dir.glob("{.gitignore,facts.json,facts/*}", base: folder).map { File.join(folder, _1) }
      paths.each { File.utime(0, 0, _1) }
      workspace.write_facts(Shop.facts)
      assert_equal [Time.at(0)], paths.map { File.mtime(_1) }.uniq
    end
  end

  # An older sigfactory left the facts for git, with a .gitattributes.
  def test_an_app_with_facts_of_an_older_sigfactory_gets_the_gitignore
    in_facts do |workspace, folder|
      FileUtils.rm_f(File.join(folder, ".gitignore"))
      File.write(File.join(folder, ".gitattributes"), "/facts.json linguist-generated=true\n")
      workspace.write_facts(Shop.facts.with(models: []))
      assert_equal Sigfactory::Workspace::IGNORED, File.read(File.join(folder, ".gitignore"))
    end
  end

  def test_a_file_that_is_missing_or_wrong_is_refused
    in_facts do |workspace, folder|
      path = File.join(folder, "facts/rack.json")
      refusal = -> { assert_raises(Sigfactory::Facts::Invalid) { Sigfactory::Facts.load(File.join(folder, "facts.json")) }.message }
      File.write(path, "{")
      assert_match(%r{\Afacts/rack\.json: not JSON}, refusal.call)
      File.write(path, %({"gem": "rake"}))
      assert_equal %(facts/rack.json.gem: expected "rack", got "rake"), refusal.call
      File.write(path, %({"gem": "rack", "bodies": [1]}))
      assert_equal "facts/rack.json.bodies[0]: expected hash, got 1", refusal.call
      File.delete(path)
      assert_equal "facts.gems: facts/rack.json is missing", refusal.call
      assert_nil workspace.facts
      app = JSON.parse(File.read(File.join(folder, "facts.json")))
      File.write(File.join(folder, "facts.json"), JSON.generate(app.merge("gems" => ["../rack"])))
      assert_equal %(facts.gems: "../rack" names no gem), refusal.call
    end
  end
end
