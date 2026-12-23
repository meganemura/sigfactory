# An untyped argument leaves the overload open, and another value of the same call takes its type from the overload
# that the checker chose. Run in an empty folder: writes s/ as forms.rb does.
require "fileutils"
FileUtils.mkdir_p("s")
def form(name, signature, body, lines, box: "def stow_item(item) = item", files: {})
  feeder = body && "class Feeder\n  #{body}\nend\n"
  shop = { "write" => {
    "app/models/stow_box.rb" => "class StowBox\n  #{box}\nend\n",
    "app/models/keep_box.rb" => "class KeepBox\n  def keep_item(item) = item\nend\n",
    "app/models/box_caller.rb" => "class BoxCaller\n  def self.go\n    KeepBox.new.keep_item(1)\n    #{lines.join("\n    ")}\n  end\nend\n"
  }.merge(feeder ? { "app/models/feeder.rb" => feeder, "sig/feeder.rbs" => "class Feeder\n  #{signature}\nend\n" } : {}).merge(files) }
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nRUN = \"(BoxCaller.go)\"\nCASES = [[#{name.inspect}, nil, \":odd\", \"StowBox#stow_item(item)\"], [\"#{name} control\", nil, \"1\", \"KeepBox#keep_item(item)\"]].freeze\n")
end
ANY = "any = JSON.parse(\"[1.5]\").first"
form("o_none", "def feed: (String) -> Integer | (Float) -> Integer", "def feed(_) = 1", [ANY, "StowBox.new.stow_item(Feeder.new.feed(any))"])
form("o_result", "def feed: (String) -> Integer | (Float) -> Float", "def feed(one) = one", [ANY, "StowBox.new.stow_item(Feeder.new.feed(any))"])
form("o_block", "def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void", "def feed(one) = yield(one)", ["kept = nil", ANY, "Feeder.new.feed(any) { |one| kept = StowBox.new.stow_item(one) }", "kept"])
form("o_block_number", "def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void", "def feed(one) = yield(one)", ["kept = nil", ANY, "Feeder.new.feed(any) { kept = StowBox.new.stow_item(_1) }", "kept"])
form("o_block_outer", "def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void", "def feed(one) = yield(one)", ["held = nil", ANY, "Feeder.new.feed(any) { |one| held = one }", "StowBox.new.stow_item(held)"])
form("o_lambda", "def feed: (String, ^(String) -> void) -> void | (Float, ^(Float) -> void) -> void", "def feed(one, run) = run.call(one)", ["kept = nil", ANY, "Feeder.new.feed(any, ->(one) { kept = StowBox.new.stow_item(one) })", "kept"])
form("o_buffer", nil, nil, ["kept = nil", "kind = JSON.parse(\"[\\\"F64\\\"]\").first.to_s.to_sym.then { |name| JSON.parse(\"[]\").first || name }", "buffer = IO::Buffer.for([1.5].pack(\"G\"))", "buffer.each(kind) { |_, one| kept = StowBox.new.stow_item(one) }", "kept"])
form("o_scan", nil, nil, ["kept = nil", "any = JSON.parse(\"[\\\"a\\\"]\").first", "\"abc\".scan(any) { |one| kept = StowBox.new.stow_item(one) }", "kept"])
form("o_block_pass", "def feed: (Float) { (Float) -> void } -> Integer | (Float) -> Float", "def feed(one, &run) = run ? 1 : one", [ANY, "run = [proc { 1 }, nil].last", "StowBox.new.stow_item(Feeder.new.feed(any, &run))"])
form("o_splat", "def feed: (Float) -> Float | (Float, Float) -> Integer", "def feed(one, two = nil) = two ? 1 : one", ["any = JSON.parse(\"[1.5]\")", "StowBox.new.stow_item(Feeder.new.feed(*any))"])
form("o_splat_more", "def feed: (Float, Float) -> Integer | (Float) -> Float", "def feed(one, two = nil) = two ? 1 : one", ["any = JSON.parse(\"[]\")", "StowBox.new.stow_item(Feeder.new.feed(1.5, *any))"])
form("o_two_files", "def feed: (String) -> Integer", "def feed(one) = one", [ANY, "StowBox.new.stow_item(Feeder.new.feed(any))"], files: { "sig/feeder_more.rbs" => "class Feeder\n  def feed: (Float) -> Float | ...\nend\n" })
form("o_below", "def feed: (String) -> Integer | (Float) -> Integer", "def feed(_) = 1", [ANY, "[Feeder.new, LowFeeder.new].last.then { |one| StowBox.new.stow_item(one.feed(any)) }"], files: { "app/models/low_feeder.rb" => "class LowFeeder < Feeder\n  def feed(one) = one\nend\n" })
form("o_key_splat", "def feed: (size: Float) -> Float | (size: Float, wide: bool) -> Integer", "def feed(size:, wide: false) = wide ? 1 : size", [ANY, "more = JSON.parse(\"{}\").to_h.transform_keys(&:to_sym)", "StowBox.new.stow_item(Feeder.new.feed(size: any, **more))"])
form("p_key_after", nil, nil, ["more = { item: \"x\" }.merge(JSON.parse(\"{}\"))", "StowBox.new.stow_item(item: 1, **more)"], box: "def stow_item(item:) = item")
form("p_key_after_loop", nil, nil, ["kept = nil", "size = 1", "2.times do", "  more = JSON.parse(\"{\\\"item\\\": \\\"x\\\"}\").transform_keys(&:to_sym)", "  kept = StowBox.new.stow_item(item: size, **more)", "end", "kept"], box: "def stow_item(item:) = item")
form("p_loop_key", nil, nil, ["kept = nil", "size = nil", "[1, \"x\"].each do |one|", "  kept = StowBox.new.stow_item(other: 1, item: size) if size", "  size = one", "end", "while size != 2", "  kept = StowBox.new.stow_item(\"item\": size, other: 1)", "  size = 2", "end", "kept"], box: "def stow_item(item:, other:) = item")
form("p_loop_other", nil, nil, ["size = 1", "kept = nil", "while size != 2", "  kept = StowBox.new.stow_item(size, 1)", "  size = (size == 1 ? \"x\" : 2)", "end", "kept"], box: "def stow_item(item, other) = item")
form("p_hash", "def feed: (Hash[Symbol, String]) -> Integer | (Hash[Symbol, Float]) -> Float", "def feed(all) = all.values.first", [ANY, "StowBox.new.stow_item(Feeder.new.feed({ size: any }))"])
form("p_hash_list", "def feed: (Array[Hash[Symbol, String]]) -> Integer | (Array[Hash[Symbol, Float]]) -> Float", "def feed(all) = all.first.values.first", [ANY, "StowBox.new.stow_item(Feeder.new.feed([{ size: any }]))"])
form("p_list_local", "def feed: (Array[String]) -> Integer | (Array[Float]) -> Float", "def feed(all) = all.first", [ANY, "list = [any]", "StowBox.new.stow_item(Feeder.new.feed(list))"])
form("p_hash_local", "def feed: (Hash[Symbol, String]) -> Integer | (Hash[Symbol, Float]) -> Float", "def feed(all) = all.values.first", [ANY, "all = { size: any }", "StowBox.new.stow_item(Feeder.new.feed(all))"])
