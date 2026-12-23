# frozen_string_literal: true

# A library outside a booted app whose class runs a private method of the app
# by a computed name, on its own self. The app reads its crate's weight, which
# is nil once the library has made one by `allocate`. ONLY picks the form.
# In the form of bin/probe. The methods take six values, as no call in the
# gems of the shop does, so the library here decides alone.
LIBRARY = "def go(kind) = send(TABLE[:pack], kind, :allocate, 1, 2, 3, 4)"
TABLE = "TABLE = { pack: [\"pack\", \"by\"].join(\"_\").to_sym }\n"
PACK = "  def one = pack_by(NamedCrate, :new, 1, 2, 3, 4)\n  private\n  def pack_by(kind, side, _a, _b, _c, _d) = kind.public_send(side)\n"
FORMS = {
  "control" => ["class OutsidePacker; #{LIBRARY}; end", "class NamedPacker\n#{PACK}end\n", "NamedPacker.new.one"],
  "above" => ["class OutsidePacker; #{LIBRARY}; end", "class NamedPacker < OutsidePacker\n#{PACK}end\n", "NamedPacker.new.go(NamedCrate)"],
  "below" => ["class OutsidePacker < NamedPacker; #{LIBRARY}; end", "class NamedPacker\n#{PACK}end\n", "OutsidePacker.new.go(NamedCrate)"],
  "below a parent that is set" => ["class OutsidePacker < Object.const_get(\"NamedPacker\"); #{LIBRARY}; end", "class NamedPacker\n#{PACK}end\n", "OutsidePacker.new.go(NamedCrate)"],
  "second name" => ["class OutsidePacker; end\nOutsideWalker = OutsidePacker\nclass OutsideWalker; #{LIBRARY}; end", "class NamedPacker < OutsidePacker\n#{PACK}end\n", "NamedPacker.new.go(NamedCrate)"]
}.freeze
name = ENV["ONLY"] || "control"
library, app, run = FORMS.fetch(name)
path = "/tmp/abovelib/#{name.tr(" ", "_")}.rb"
Dir.mkdir("/tmp/abovelib") unless Dir.exist?("/tmp/abovelib")
File.write(path, "#{TABLE}#{library}\n")
start = library.include?("NamedPacker") ? "Rails.application.config.to_prepare { require #{path.inspect} }\n" : "require #{path.inspect}\n"
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "config/initializers/packer.rb" => start, "app/models/named_packer.rb" => app,
                      "app/models/named_crate.rb" => "class NamedCrate\n  def initialize = @weight = 1\n  def weight = @weight\nend\n" } }.freeze
CASES = [[name, nil, "(it = #{run}).weight", "NamedCrate#weight"]].freeze
puts FORMS.keys if ENV["NAMES"]
