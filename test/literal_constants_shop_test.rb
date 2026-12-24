# frozen_string_literal: true

# The types of LiteralConstants on the booted shop: only the booted app
# says which names a library holds.
require "test_helper"

class LiteralConstantsShopTest < Minitest::Test
  FILES = {
    "app/models/crate.rb" => <<~SRC,
      class Crate
        SHELF_DAYS = 90
        SHELF_NAMES = %w[top low].freeze
        VERSION = "own"
        SHELF_ROOM = 2
        def self.own = 1
        private_constant :SHELF_ROOM
        SHELF_KIND = "plain"
        def SHELF_KIND.first = :own
        # Ruby takes `new` away from the classes of these two.
        SHELF_OWNER = nil
        SHELF_TEXT = Encoding::UTF_8
        SHELF_ROWS = [["a"], ["b"]].freeze
        SHELF_MARKS = { "a" => { b: 1 } }.freeze
      end
    SRC
    # A task no checker reads writes the name with the same type.
    "lib/tasks/crate.rake" => "Crate.const_set(:SHELF_DAYS, 3)\n"
  }.freeze

  def test_a_constant_has_the_type_of_its_literal
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      FILES.each { |path, text| Probe.write(root, path, text) }
      assert_equal({ "SHELF_DAYS" => "::Integer", "SHELF_KIND" => "untyped", "SHELF_MARKS" => "::Hash[untyped, ::Hash[untyped, untyped]]", "SHELF_NAMES" => "::Array[::String]", "SHELF_OWNER" => "untyped", "SHELF_ROOM" => "::Integer", "SHELF_ROWS" => "::Array[::Array[untyped]]", "SHELF_TEXT" => "untyped", "VERSION" => "::String" }, constants(root))
      _, out, = Shop.sigfactory(root, "assumed")
      assert_includes out, "written with a literal: #{Sigfactory::LiteralConstants::PREMISE}"
      config = File.join(root, "config/sigfactory.rb")
      kept = File.read(config)
      File.write(config, "#{kept}\nSigfactory.does_not_hold #{Sigfactory::LiteralConstants::PREMISE.inspect}\n")
      assert_equal ["untyped"], constants(root).values.uniq
      File.write(config, kept)
      Probe.write(root, "lib/tasks/crate.rake", "Crate.const_set(:SHELF_DAYS, :late)\n")
      assert_equal "untyped", constants(root)["SHELF_DAYS"]
      Probe.write(root, "lib/tasks/crate.rake", "Crate.const_set(name, :late)\n")
      assert_equal ["untyped"], constants(root).values.uniq
    end
  end

  # Net::HTTP holds SSL_IVNAMES, SSL_ATTRIBUTES, IDEMPOTENT_METHODS_, and VERSION.
  BESIDE = {
    # The module around the library's class is not in the class's name.
    "Opened" => "module Opened\n  SSL_IVNAMES = 5\n  class Net::HTTP\n    def self.names_inside = SSL_IVNAMES\n  end\nend\n",
    # A module of the app that code gives the library's class.
    "Handed" => "module Handed\n  IDEMPOTENT_METHODS_ = 5\n  def self.now = Net::HTTP.include(Handed)\nend\n",
    # A class of the app below the library's.
    "Lowered" => "class Lowered < Net::HTTP\n  SSL_ATTRIBUTES = 5\nend\n",
    # No read finds both.
    "Alone" => "class Alone\n  VERSION = 5\n  def self.own = VERSION\nend\n"
  }.freeze

  def test_a_name_that_a_library_holds_too
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      BESIDE.each { |name, text| Probe.write(root, "app/models/#{name.downcase}.rb", "require \"net/http\"\n#{text}") }
      assert_equal({ "Alone" => "::Integer", "Handed" => "untyped", "Lowered" => "untyped", "Opened" => "untyped" }, beside(root))
      # A template reads through every helper of its view.
      Probe.write(root, "app/views/orders/_version.html.erb", "<%= VERSION %>\n")
      assert_equal "untyped", beside(root)["Alone"]
    end
  end

  def beside(root)
    status, out, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, out + err
    BESIDE.to_h { |name, _| [name, File.read(File.join(root, "sig/sigfactory/#{name.downcase}.rbs"))[/^\s+(?:SSL_IVNAMES|IDEMPOTENT_METHODS_|SSL_ATTRIBUTES|VERSION): (.*)$/, 1]] }.sort.to_h
  end

  # Files that may write the name, each alone beside one class. None is in a
  # folder that Rails loads.
  WRITES = {
    "bin/backfill" => "#!/usr/bin/env rails runner\nCrate::LIMIT = ENV.fetch(\"LIMIT\", \"10\")\n",
    "scripts/backfill" => "Crate::LIMIT = ENV.fetch(\"LIMIT\", \"10\")\n",
    "Thorfile" => "Crate::LIMIT = \"10\"\n",
    "config/limits.yml" => "<% Crate::LIMIT = \"10\" %>\nshared:\n  a: 1\n",
    "tmp/override.rb" => "Crate::LIMIT = \"10\"\n",
    "vendor/limits/override.rb" => "Crate::LIMIT = \"10\"\n",
    "config/limits.rules" => "Crate::LIMIT = \"10\"\n",
    "app/views/crates/show.html.erb" => "<% Crate.const_set(name, 1) %>\n",
    "lib/tasks/load.rake" => "file = Rails.root.join(\"config\", \"limits.txt\")\nload file\n",
    "lib/legacy.rb" => "# encoding: Shift_JIS\nTITLE = \"\x95\\\"; Crate::LIMIT = \"10\"; MARK = \".size # \"\n",
    "gemfiles/extra.gemfile" => "Crate.constants.each { |name| Crate.const_set(name, \"10\") }\n",
    "lib/limits.dat" => "Crate::LIMIT = \"10\"\n\0\x01\xFF"
  }.freeze

  def test_every_file_of_the_app_counts
    assert_equal({ "Crate::LIMIT" => "::Integer" }, alone)
    WRITES.each { |path, text| assert_empty alone { |root| Probe.write(root, path, text) }, path }
    # An asset, or a note, where some text spells its name.
    note = { "docs/limits.txt" => "Crate.constants.each { |name| Crate.const_set(name, \"10\") }\n" }
    assert_equal({ "Crate::LIMIT" => "::Integer" }, alone { |root| write(root, note) })
    assert_empty(alone { |root| write(root, note.merge("lib/tasks/notes.rake" => "Notes.read(\"limits.txt\")\n")) })
    # A folder that several apps share, as a link.
    assert_empty(alone { |root| Dir.mkdir("#{root}/../common") && File.write("#{root}/../common/crate.rb", "Crate::LIMIT = \"10\"\n") && File.symlink("#{root}/../common", "#{root}/app/shared") })
    assert_equal({ "Crate::LIMIT" => "::Integer" }, alone { |root| File.symlink(root, "#{root}/app/again") })
  end

  # Files that Ruby refuses, as a load of one shows, and that no engine runs.
  def test_a_file_that_is_no_code_takes_nothing
    kept = { "app/assets/images/logo.png" => "\x89PNG\r\n\x1A\n\0LIMIT = 1", "README.md" => "# Limits\n\nRun `Crate.const_set(:LIMIT, 1)` to try.\n", "config/main.cf" => "smtpd_milters = inline:{ a }\n" }
    assert_equal({ "Crate::LIMIT" => "::Integer" }, alone { |root| write(root, kept) })
  end

  # A task loads a file by its path. Another file with the same ending says
  # nothing of it.
  def test_a_load_counts_by_the_file_it_reaches
    load = ->(path) { "load Rails.root.join(#{path})\n" }
    late = "Crate.const_set(:LIMIT, false)\n__END__\n#{"a" * 1_000_000}"
    same = { "lib/config/limits.rb" => "# No constant here.\n" }
    assert_empty(alone { |root| write(root, same.merge("config/limits.rb" => late, "lib/tasks/load.rake" => load.(%("config", "limits.rb")))) })
    assert_equal({ "Crate::LIMIT" => "::Integer" }, alone { |root| write(root, same.merge("lib/tasks/load.rake" => load.(%("lib/config/limits.rb")))) })
    # A file of another kind, one out of the app, and one through a link.
    assert_empty(alone { |root| write(root, same.merge("node_modules/config/limits.rb" => late, "lib/tasks/load.rake" => load.(%("node_modules/config/limits.rb")))) })
    assert_empty(alone { |root| write(root, same.merge("../config/limits.rb" => late, "lib/tasks/load.rake" => load.(%("..", "config/limits.rb")))) })
    assert_empty(alone { |root| write(root, same.merge("lib/tasks/load.rake" => load.(%("lib/linked/limits.rb")))) && File.symlink("#{root}/lib/config", "#{root}/lib/linked") })
  end

  # `__dir__` in a file that a link leads to is the folder of the file.
  def test_a_linked_file_loads_from_its_own_folder
    files = { "../common/tasks/load.rake" => "load \"#{"\#{__dir__}"}/../limits.rb\"\n", "lib/limits.rb" => "# No constant here.\n" }
    assert_empty(alone { |root| write(root, files) && File.symlink("#{root}/../common/tasks", "#{root}/lib/tasks") })
    assert_equal({ "Crate::LIMIT" => "::Integer" }, alone { |root| write(root, files.merge("../common/limits.rb" => "# Nor here.\n")) && File.symlink("#{root}/../common", "#{root}/lib/common") })
  end

  def write(root, files) = files.each { |path, text| Probe.write(root, path, text) }

  def alone
    Dir.mktmpdir do |dir|
      root = File.join(dir, "app0")
      Probe.write(root, "app/models/crate.rb", "class Crate\n  LIMIT = 90\nend\n")
      yield root if block_given?
      Sigfactory::Workspace.new(root).send(:literal_constants, Shop.facts.with(held_constants: { "Crate::LIMIT" => "Integer" }, beside_constants: {}))
    end
  end

  def constants(root)
    status, out, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, out + err
    File.read(File.join(root, "sig/sigfactory/crate.rbs")).scan(/^\s+([A-Z_]+): (.*)$/).sort.to_h
  end
end
