# frozen_string_literal: true

require "test_helper"

class LoadedFilesTest < Minitest::Test
  def test_a_text_that_does_something_as_ruby_is_code
    assert Sigfactory::LoadedFiles.code?("Time.singleton_class.prepend(OddZone)\n")
    assert Sigfactory::LoadedFiles.code?("LIMIT = 3\n")
    assert Sigfactory::LoadedFiles.code?("reload!\n")
    assert Sigfactory::LoadedFiles.code?("`make`\n")
  end

  def test_data_and_prose_are_no_code
    refute Sigfactory::LoadedFiles.code?(%({"name": "shop", "ports": [80, 443], "open": true}\n))
    refute Sigfactory::LoadedFiles.code?(%({"at": null, "text": "\#{ERB}"}\n{"at": 1}\n))
    assert Sigfactory::LoadedFiles.code?(%({"at": null}\nreload!\n))
    refute Sigfactory::LoadedFiles.code?(%({"ignored": [{"note": null, "line": 3}]}\n))
    refute Sigfactory::LoadedFiles.code?('{"code": "class_eval(\\"def #{name}\\n\\")", "note": null}')
    assert Sigfactory::LoadedFiles.code?('["#{Box.new}"]')
    refute Sigfactory::LoadedFiles.code?("# notes\n\n42\n")
    refute Sigfactory::LoadedFiles.code?("The shop opens at nine.\nIt closes at five.\n")
    refute Sigfactory::LoadedFiles.code?("")
  end

  def test_a_text_names_a_file_by_its_whole_name_or_as_require_does
    paths = %w[tmp/late.rules tmp/patch.rb vendor/other.rules log/patch]
    named = ->(text) { Sigfactory::LoadedFiles.named(paths, [text]) }
    assert_equal %w[tmp/late.rules], named.("load Rails.root.join('tmp', 'late.rules')")
    assert_equal %w[tmp/late.rules], named.('load "#{Rails.root}/tmp/late.rules"')
    assert_equal %w[tmp/patch.rb], named.("load 'tmp/patch.rb'")
    assert_equal %w[tmp/patch.rb log/patch], named.("require_relative '../tmp/patch'")
    assert_empty named.("load 'late'")
    assert_empty Sigfactory::LoadedFiles.named(paths, [])
  end

  # The one list of the files that no check reads.
  # A literal that only ends a name does not say which file runs.
  def test_a_load_spells_a_file_only_where_the_text_gives_the_whole_name
    ['require_relative stem + ".rb"', 'load %w[tmp special].join("_")', 'load "#{name}.rb"', 'load parts.join("/")', 'require_relative "tmp/" + stem + ".rb"'].each do |code|
      assert Sigfactory::LoadedFiles.unspelled?(code), code
    end
    ['load "special.rb"', 'load Rails.root.join("special.rb")', 'load Rails.root + "special.rb"', 'load folder + "/special.rb"', 'load File.join(folder, "special.rb")', 'load "#{folder}/special.rb"'].each do |code|
      refute Sigfactory::LoadedFiles.unspelled?(code), code
    end
  end

  def test_other_texts_hold_every_file_that_ruby_would_run
    Dir.mktmpdir do |dir|
      late = "Time.singleton_class.prepend(OddZone)\n"
      Probe.write(dir, "app/models/shelf.rb", "load Rails.root.join('tmp/late.rb')\n")
      Probe.write(dir, "lib/factory.rules", late)
      Probe.write(dir, "config/limits", late)
      Probe.write(dir, "lib/data.json", %({"name": "shop"}\n))
      Probe.write(dir, "lib/notes.txt", "The shop opens at nine.\n")
      Probe.write(dir, "lib/shop.rbs", "class Shop\nend\n")
      Probe.write(dir, "app/assets/images/logo.png", "\x89PNG\0\0")
      Probe.write(dir, "tmp/late.rb", "load 'log/later.rules'\n")
      Probe.write(dir, "tmp/unnamed.rb", late)
      Probe.write(dir, "log/later.rules", late)
      Probe.write(dir, "vendor/bundle/ruby/3.4.0/gems/late/lib/late.rb", late)
      Probe.write(dir, ".sigfactory/late.rb", late)
      others = Sigfactory::Workspace.new(dir).other_texts(["app/models/shelf.rb"])
      assert_equal %w[config/limits lib/factory.rules log/later.rules tmp/late.rb], others.keys.sort
      assert_equal late, others["lib/factory.rules"]
    end
  end

  def test_a_listing_reaches_a_folder_that_no_text_spells
    ["tmp/**/*.rules", "**/*.rules"].each do |pattern|
      Dir.mktmpdir do |dir|
        Probe.write(dir, "app/models/shelf.rb", "load Rails.root.join('tmp/loader.rb')\n")
        Probe.write(dir, "tmp/loader.rb", "Dir['#{pattern}'].each { |file| load file }\n")
        Probe.write(dir, "tmp/generated/deep/count.rules", "GiftCoupon.define_singleton_method(:count) { 'local' }\n")
        Probe.write(dir, "tmp/generated/server.pid", "4321\n")
        Probe.write(dir, "log/shop.log", "puts :shop\n")
        others = Sigfactory::Workspace.new(dir).other_texts(["app/models/shelf.rb"])
        assert_equal %w[tmp/generated/deep/count.rules tmp/loader.rb], others.keys.sort, pattern
      end
    end
  end

  # A Procfile, a Makefile, a crontab, a workflow, and a list of jobs hand
  # Ruby to a program, and nothing else of them is code.
  def test_the_code_that_a_file_gives_a_program_to_run
    given = ->(path, text) { Sigfactory::LoadedFiles.commands(path, text) }
    assert_equal "\n;Shelf.sweep(1);", given.("Procfile", "web: bin/puma\nclock: bin/rails runner \"Shelf.sweep(1)\"\n")
    assert_equal ";Shelf.sweep(\"a\") # && echo done", given.("Procfile", "clock: rails r \"Shelf.sweep(\\\"a\\\")\" && echo done\n")
    assert_equal "\n;a = 1;;Shelf.sweep(a);", given.("Makefile", "sweep:\n\truby -Ilib -r./shelf -e 'a = 1' -e 'Shelf.sweep(a)'\n")
    assert_equal "; Shelf.sweep >> log/cron.log", given.("config/crontab", "0 1 * * * cd /app && bin/rails runner -e production Shelf.sweep >> log/cron.log\n")
    assert_equal "\n;# - <<'RUBY'\n    Shelf.sweep\n", given.(".github/workflows/sweep.yml", "  run: |\n    bin/rails runner - <<'RUBY'\n    Shelf.sweep\n    RUBY\n")
    assert_equal "\n\n;Shelf.sweep", given.("config/recurring.yml", "production:\n  sweep:\n    command: \"Shelf.sweep\"\n    schedule: every hour\n")
    assert_equal "\n;\n      a = 1\n      Shelf.sweep(a)", given.("config/recurring.yml", "  sweep:\n    command: |\n      a = 1\n      Shelf.sweep(a)\n    schedule: every hour\n")
    assert_nil given.("README.md", "Run `bin/rails runner \"Shelf.sweep\"`.\n")
    assert_nil given.("docker-compose.yml", "    command: bundle exec puma\n")
    assert_nil given.("Makefile", "all:\n\truby test/all.rb\n\tgrep \"a\" -e b\n\tbin/rails routes\n")
  end
end
