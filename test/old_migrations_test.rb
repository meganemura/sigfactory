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

  NO_TEXT = ->(_) {} #: ^(String) -> String?

  def test_the_files_that_have_a_version
    texts = { "db/data/20250101000000_fill.rb" => "class Fill < ActiveRecord::Migration[8.1]\nend\n", "db/seeds/001_users.rb" => "User.create!\n" }
    versions = %w[db/migrate/20250101000000_add_notes.rb db/queue_migrate/002_add_jobs.rb db/migrate/old/3_add_x.rb engines/box/db/migrate/4_add_y.rb
                  db/data/20250101000000_fill.rb db/seeds/001_users.rb db/migrate/helper.rb db/schema.rb app/models/1_order.rb]
    assert_equal [20250101000000, 2, 3, 4, 20250101000000, nil, nil, nil, nil], versions.map { |path| Sigfactory::OldMigrations.version(path) { texts[_1] } }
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
      kept, old = Sigfactory::OldMigrations.apart(found, after:, named:, &NO_TEXT)
      assert_equal found.sort_by(&:path), (kept + old).sort_by(&:path)
      assert_equal versions.map { ["db/migrate/#{_1}_x.rb", _1] }.select { |path, version| version <= after && !named.include?(path) }.map(&:first), old.map(&:path)
      assert_equal [found, []], Sigfactory::OldMigrations.apart(found, after: nil, &NO_TEXT)
    end
  end

  def test_the_version_is_read_from_the_text
    assert_nil Sigfactory::Plain.migrations_after(nil)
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
      _, out, err = Shop.sigfactory(dir, "init")
      assert_equal 20250101000000, Sigfactory::Plain.migrations_after(File.read(File.join(dir, "config/sigfactory.rb")))
      assert_empty listed(out), out
      # The third is the untyped call that a run with a baseline reports too.
      assert_includes err, "left out 3 diagnostics in migrations up to 20250101000000"

      File.write(File.join(dir, "db/migrate/20250201000000_fill_new.rb"), "class FillNew < ActiveRecord::Migration[8.1]\n  def up = Order.where(statsu: 1).delete_all\nend\n")
      _, out, err = Shop.sigfactory(dir, "check")
      assert_equal %w[20250201000000], listed(out).uniq, out
      refute_includes err, "no longer"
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
