# frozen_string_literal: true

require "test_helper"
require "json"

# A library that gets an object of a class calls a class method of it with
# another name than the app's callers give.
class LibraryCallsShopTest < Minitest::Test
  CRATE = "class NamedCrate\n  def initialize = @weight = 1\n  def weight = @weight\nend\n"
  PACKER = "class NamedPacker\n  def self.pack_by(kind, side) = kind.public_send(side)\n  def one = NamedPacker.pack_by(NamedCrate, :new)\nend\n"

  def test_the_name_a_library_gives_a_class_method
    Shop.require!(self)

    Dir.mktmpdir do |outside|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")
        written = lambda do
          status, _out, err = Shop.sigfactory(dir, "rbs")
          assert_equal 0, status, err
          File.read(File.join(dir, "sig/sigfactory/named_crate.rbs"))[/def weight: .* -> (.*)$/, 1]
        end
        asked = -> { JSON.parse(File.read(File.join(dir, ".sigfactory/facts.json"))).fetch("library_calls") }
        Probe.write(dir, "app/models/named_crate.rb", CRATE)
        assert_equal ["::Integer", {}], [written.(), asked.()]

        library = File.join(outside, "packer.rb")
        File.write(library, "module Packer\n  def self.go(crate, kind) = crate.class.pack_by(kind, :new)\nend\n")
        Probe.write(dir, "app/models/named_packer.rb", PACKER)
        Probe.write(dir, "config/initializers/packer.rb", "require #{library.inspect}\n")
        # A new call by a parameter's name reads the libraries again. The rows
        # with no name are sends in the shop's gems whose name a method gives,
        # which may be any; they pass too little for this method.
        assert_equal ["::Integer", { "NamedPacker.pack_by" => [[], [nil, "new"], [nil]] }], [written.(), asked.()]

        File.write(library, "module Packer\n  def self.go(crate, kind) = crate.class.pack_by(kind, :allocate)\nend\n")
        FileUtils.rm_f(File.join(dir, ".sigfactory/facts.json"))
        assert_equal ["(::Integer | nil)", { "NamedPacker.pack_by" => [[], [nil, "allocate"], [nil]] }], [written.(), asked.()]
      end
    end
  end
end
