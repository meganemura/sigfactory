# frozen_string_literal: true

require "test_helper"
require "hegel"
require_relative "init_fixture"

# Sigfactory.check_migrations_after: which files count as migrations up to
# the version, how the config is read, and what check, baseline, and init
# say of them.
class OldMigrationsTest < Minitest::Test
  include InitFixture
  include Hegel::Syntax::Methods

  MIGRATION = ->(path) { "class #{File.basename(path, ".rb").sub(/\A\d+_/, "").split("_").map(&:capitalize).join} < ActiveRecord::Migration[8.1]\nend\n" } #: ^(String) -> String?
  ALONE = ->(_) { [] } #: ^(String) -> Array[String]

  # A file is a migration by its class, wherever it lies: a test of one, a
  # seed that names the class in a comment, and a file that does not parse
  # are none.
  def test_the_files_that_have_a_version
    {
      "db/migrate/20250101000000_add_notes.rb" => [20250101000000, "class AddNotes < ActiveRecord::Migration[8.1]\nend\n"],
      "db/queue_migrate/002_add_api_key.rb" => [2, "class Row; end\nclass AddAPIKey < ::ActiveRecord::Migration\nend\n"],
      "db/data/3_fill.active_storage.rb" => [3, "class Fill < ActiveRecord::Migration[8.1]\nend\n"],
      "test/db/migrate/20250101000000_add_notes_test.rb" => [nil, "class AddNotes < ActiveRecord::Migration[8.1]\nend\nclass AddNotesTest < ActiveSupport::TestCase\nend\n"],
      "db/seeds/001_users.rb" => [nil, "# class Users < ActiveRecord::Migration[8.1]\nUser.create!\n"],
      "db/migrate/4_add_x.rb" => [nil, "class AddX < ActiveRecord::Migration[8.1]\n"],
      "db/migrate/5_add_y.rb" => [nil, "class AddY < Base\nend\n"],
      "db/migrate/helper.rb" => [nil, "class Helper < ActiveRecord::Migration[8.1]\nend\n"],
      "db/migrate/6_gone.rb" => [nil, nil]
    }.each { |path, (version, text)| assert_equal [path, version], [path, Sigfactory::OldMigrations.version(path) { text }] }
  end

  # A folder that counts its files gets its next one with a low number, so
  # the time that another folder reached says nothing of it.
  def test_a_count_is_old_only_where_its_folder_went_on_to_times
    old = ->(version, after, beside = []) { Sigfactory::OldMigrations.old?(version, after, beside) }
    assert old.(20240101000000, 20250101000000)
    refute old.(20250201000000, 20250101000000)
    refute old.(2, 20250101000000, %w[001_add_jobs.rb 002_add_more.rb])
    assert old.(2, 20250101000000, %w[002_add_more.rb 20240101000000_add_notes.rb])
    assert old.(2, 5)
    refute old.(20250101000000, 5)
  end

  # Whatever the versions are, nothing is lost, a finding is set apart only
  # for a migration up to the version, and a file asked about by name keeps
  # its findings.
  def test_each_finding_is_shown_or_counted
    Hegel.test(test_cases: 200, seed: 7) do |tc|
      versions = tc.draw(arrays(integers(min_value: 0, max_value: 20), max_size: 8))
      after = tc.draw(integers(min_value: 0, max_value: 20))
      named = tc.draw(arrays(integers(min_value: 0, max_value: 20), max_size: 3)).map { "db/migrate/#{_1}_x.rb" }
      found = [finding("app/models/order.rb"), *versions.map { finding("db/migrate/#{_1}_x.rb") }]
      kept, old = Sigfactory::OldMigrations.apart(found, after:, beside: ALONE, named:, &MIGRATION)
      assert_equal found.sort_by(&:path), (kept + old).sort_by(&:path)
      assert_equal versions.map { ["db/migrate/#{_1}_x.rb", _1] }.select { |path, version| version <= after && !named.include?(path) }.map(&:first), old.map(&:path)
      assert_equal [found, []], Sigfactory::OldMigrations.apart(found, after: nil, beside: ALONE, &MIGRATION)
    end
  end

  def test_the_version_is_read_from_the_text
    assert_nil Sigfactory::Plain.migrations_after(nil)
    assert_equal 1, Sigfactory::Plain.migrations_after("::Sigfactory.check_migrations_after = 1\n")
    assert_nil Sigfactory::Plain.migrations_after("# Sigfactory.check_migrations_after = 1\n")
    assert_equal 20250101000000, Sigfactory::Plain.migrations_after("Sigfactory.check_db = true\nSigfactory.check_migrations_after = 2025_01_01_000000\n")
    ["Sigfactory.check_migrations_after = \"20250101000000\"\n", "Sigfactory.check_migrations_after = ENV[\"V\"].to_i\n",
     "if ENV[\"CI\"]\n  Sigfactory.check_migrations_after = 1\nend\n"].each do |text|
      error = assert_raises(Sigfactory::Plain::Unreadable) { Sigfactory::Plain.migrations_after(text) }
      assert_match(/\Aconfig\/sigfactory\.rb:[12]: check_migrations_after takes the version of a migration/, error.message)
    end
  end

  def test_the_config_names_the_newest_migration
    text = Sigfactory::Init.config([], migration: 20250101000000)
    assert text.start_with?(Sigfactory::Init.config([]))
    assert_equal 20250101000000, Sigfactory::Plain.migrations_after(text)
  end

  # The old migration calls a model that is gone. Its findings are counted
  # and not listed, and the one after the version is checked as other code.
  # check, baseline, and a run with JSON say the same.
  def test_the_check_lists_the_migrations_after_the_version
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      migrations(dir)

      _, all, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[20240101000000 20250101000000], listed(all), all
      assert_includes err, "2 of these are in migrations; to list only the ones still to run, add Sigfactory.check_migrations_after = VERSION to config/sigfactory.rb, with the version of the last one that ran everywhere (the newest here is 20250101000000)"

      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_migrations_after = 20240101000000\n", mode: "a")
      left = "sigfactory: left out 1 diagnostic in migrations up to 20240101000000 (Sigfactory.check_migrations_after); name a migration to see its own\n"
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal 1, status
      assert_equal %w[20250101000000], listed(out), out
      assert_includes err, left
      refute_includes err, "are in migrations"

      _, json, err = Shop.sigfactory(dir, "check", "--no-baseline", "--json", "db")
      assert_equal %w[20250101000000], json.lines.map { JSON.parse(_1).fetch("path")[/\d{14}/] }.compact
      assert_includes err, left

      _, named, err = Shop.sigfactory(dir, "check", "--no-baseline", "db/migrate/20240101000000_fill_gone.rb")
      assert_equal %w[20240101000000], listed(named), named
      refute_includes err, "left out"

      _, _, err = Shop.sigfactory(dir, "baseline")
      assert_includes err, left
      refute_includes File.read(File.join(dir, ".sigfactory/baseline.json")), "20240101000000"
    end
  end

  # A new app starts with the migrations it writes from then on, and the
  # check that follows finds the baseline as init left it.
  def test_init_starts_after_the_newest_migration
    Dir.mktmpdir do |dir|
      bare(dir)
      migrations(dir)
      # A second database that counts its migrations.
      FileUtils.mkdir_p(File.join(dir, "db/queue_migrate"))
      File.write(File.join(dir, "db/queue_migrate/001_add_jobs.rb"), "class AddJobs < ActiveRecord::Migration[8.1]\nend\n")
      _, out, err = Shop.sigfactory(dir, "init")
      assert_equal 20250101000000, Sigfactory::Plain.migrations_after(File.read(File.join(dir, "config/sigfactory.rb")))
      assert_empty listed(out), out
      # The third is the untyped call that a run with a baseline reports too.
      assert_includes err, "left out 3 diagnostics in migrations up to 20250101000000"

      File.write(File.join(dir, "db/migrate/20250201000000_fill_new.rb"), "class FillNew < ActiveRecord::Migration[8.1]\n  def up = Order.where(statsu: 1).delete_all\nend\n")
      _, out, err = Shop.sigfactory(dir, "check")
      assert_equal %w[20250201000000], listed(out).uniq, out
      refute_includes err, "no longer"

      File.write(File.join(dir, "db/queue_migrate/002_fill_jobs.rb"), "class FillJobs < ActiveRecord::Migration[8.1]\n  def up = Order.where(statsu: 1).delete_all\nend\n")
      _, out, = Shop.sigfactory(dir, "check")
      assert_includes out, "db/queue_migrate/002_fill_jobs.rb:2"
    end
  end

  def test_a_version_that_is_no_number_stops_the_run
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_migrations_after = \"20240101000000\"\n", mode: "a")
      status, _, err = Shop.sigfactory(dir, "check")
      assert_equal 1, status
      assert_match(/config\/sigfactory\.rb:\d+: check_migrations_after takes the version of a migration/, err)
    end
  end

  private

  def finding(path)
    Sigfactory::Diagnostic.new(path:, line: 1, column: 0, severity: "error", id: "Ruby::NoMethod", message: "m", model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
  end

  def listed(out) = out.lines.filter_map { _1[%r{\Adb/migrate/(\d+)_\w+\.rb:}, 1] }

  def migrations(dir)
    FileUtils.mkdir_p(File.join(dir, "db/migrate"))
    File.write(File.join(dir, "db/migrate/20240101000000_fill_gone.rb"), "class FillGone < ActiveRecord::Migration[8.1]\n  def up = Order.gone_since\nend\n")
    File.write(File.join(dir, "db/migrate/20250101000000_fill_status.rb"), "class FillStatus < ActiveRecord::Migration[8.1]\n  def up = Order.where(statsu: 1).delete_all\nend\n")
  end
end
