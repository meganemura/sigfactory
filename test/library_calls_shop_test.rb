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

        # A library may hand the name on where no file shows it, so the type
        # stands on a premise that has a name and can be withdrawn.
        premise = Sigfactory::GivenNames::PREMISE
        _, out, err = Shop.sigfactory(dir, "assumed")
        assert_includes out, "app/models/named_packer.rb:2: #{premise}\n"
        assert_match(/^1 send read for the names that the app's callers pass; up to \d+ types from the code of methods may stand on it$/, err)
        _, out, = Shop.sigfactory(dir, "assumed", "--json")
        assert_includes out.lines(chomp: true), JSON.generate({ path: "app/models/named_packer.rb", line: 2, assumed: premise })
        # So does a send in a method of an object, and code in a string. A
        # name that the text gives in part stands on no caller.
        # Each takes two arguments, since the gems' sends of any name pass one.
        Probe.write(dir, "app/models/named_relay.rb", "class NamedRelay\n  def relay(row, target) = row.send(target)\n  def go = relay(NamedCrate.new, :weight)\n  def self.mark(word, kept) = class_eval(\"def \#{word}_mark = 1\")\n  mark :red, 1\n  def part(word) = NamedCrate.new.send(\"\#{word}ght\")\nend\n")
        begin
          ENV["SIGFACTORY_SEEN_CALLERS"] = "1"
          _, out, = Shop.sigfactory(dir, "assumed")
          assert_equal %w[named_packer.rb:2 named_relay.rb:2 named_relay.rb:4], out.lines.grep(/library names/).map { _1[/\w+\.rb:\d+/] }
        ensure
          ENV.delete("SIGFACTORY_SEEN_CALLERS")
        end
        FileUtils.rm_f(File.join(dir, "app/models/named_relay.rb"))
        config = File.join(dir, "config/sigfactory.rb")
        kept = File.read(config)
        File.write(config, "#{kept}Sigfactory.does_not_hold #{premise.inspect}\n")
        assert_equal "(::Integer | nil)", written.()
        _, out, = Shop.sigfactory(dir, "assumed")
        refute_includes out, premise
        File.write(config, kept)

        File.write(library, "module Packer\n  def self.go(crate, kind) = crate.class.pack_by(kind, :allocate)\nend\n")
        FileUtils.rm_f(File.join(dir, ".sigfactory/facts.json"))
        assert_equal ["(::Integer | nil)", { "NamedPacker.pack_by" => [[], [nil, "allocate"], [nil]] }], [written.(), asked.()]
      end
    end
  end
end
