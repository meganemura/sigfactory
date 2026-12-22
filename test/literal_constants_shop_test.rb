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
      end
    SRC
    # A task no checker reads writes the name with the same type.
    "lib/tasks/crate.rake" => "Crate.const_set(:SHELF_DAYS, 3)\n"
  }.freeze

  def test_a_constant_has_the_type_of_its_literal_where_the_switch_is_on
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      FILES.each { |path, text| Probe.write(root, path, text) }
      assert_equal({ "SHELF_DAYS" => "untyped", "SHELF_KIND" => "untyped", "SHELF_NAMES" => "untyped", "SHELF_ROOM" => "untyped", "VERSION" => "untyped" }, constants(root))
      ENV["SIGFACTORY_LITERAL_CONSTANTS"] = "1"
      assert_equal({ "SHELF_DAYS" => "::Integer", "SHELF_KIND" => "untyped", "SHELF_NAMES" => "::Array[::String]", "SHELF_ROOM" => "untyped", "VERSION" => "untyped" }, constants(root))
      _, out, = Shop.sigfactory(root, "assumed")
      assert_includes out, "written with a literal: #{Sigfactory::LiteralConstants::PREMISE}"
      Probe.write(root, "lib/tasks/crate.rake", "Crate.const_set(:SHELF_DAYS, :late)\n")
      assert_equal "untyped", constants(root)["SHELF_DAYS"]
      Probe.write(root, "lib/tasks/crate.rake", "Crate.const_set(name, :late)\n")
      assert_equal ["untyped"], constants(root).values.uniq
    end
  ensure
    ENV.delete("SIGFACTORY_LITERAL_CONSTANTS")
  end

  def constants(root)
    status, out, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, out + err
    File.read(File.join(root, "sig/sigfactory/crate.rbs")).scan(/^\s+([A-Z_]+): (.*)$/).sort.to_h
  end
end
