# frozen_string_literal: true

require "test_helper"

# A method of a library's class that calls a method on its own self comes to a
# private method of the app only on an object of that class.
class LibraryCallsAboveShopTest < Minitest::Test
  CRATE = "class NamedCrate\n  def initialize = @weight = 1\n  def weight = @weight\nend\n"
  LIBRARY = "class OutsidePacker\n  def go(kind) = pack_by(kind, :allocate, 1, 2, 3, 4)\nend\n"
  # The method takes as many values as no call by a computed name in the
  # shop's gems passes, so the library of the test decides alone.
  PACKER = "class NamedPacker%s\n  def one = pack_by(NamedCrate, :new, 1, 2, 3, 4)\n\n  private\n\n  def pack_by(kind, side, _one, _two, _three, _four) = kind.public_send(side)\nend\n"

  def test_a_library_class_above_the_apps_class_alone_counts
    Shop.require!(self)

    Dir.mktmpdir do |outside|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")
        library = File.join(outside, "outside_packer.rb")
        File.write(library, LIBRARY)
        Probe.write(dir, "config/initializers/packer.rb", "require #{library.inspect}\n")
        Probe.write(dir, "app/models/named_crate.rb", CRATE)
        weight = lambda do |above|
          Probe.write(dir, "app/models/named_packer.rb", format(PACKER, above))
          status, _out, err = Shop.sigfactory(dir, "rbs")
          assert_equal 0, status, err
          File.read(File.join(dir, "sig/sigfactory/named_crate.rbs"))[/def weight: .* -> (.*)$/, 1]
        end
        assert_equal "::Integer", weight.("")
        assert_equal "(::Integer | nil)", weight.(" < OutsidePacker")
        assert_equal "::Integer", weight.("")
      end
    end
  end
end
