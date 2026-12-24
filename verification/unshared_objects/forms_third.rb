# frozen_string_literal: true

# ruby forms_third.rb writes 45 forms to n2/ for head bc363a221: nine ways to an
# object or its class, each with five ways to run a method by a name that no
# call spells.
KEPT = "class Kept\n  def weigh_in(item) = $seen = item\n  def me = self\nend\n"
def n(name, go, more = {}, kept: KEPT, run: "UserOf.new.go")
  w = { "app/models/kept.rb" => kept, "app/models/user_of.rb" => "class UserOf\n  MSG = [:weigh_in, :odd].freeze\n  def plain = Kept.new.weigh_in(1)\n" + go.gsub(/^/, "  ") + "\nend\n" }.merge(more)
  File.write("n2/#{name}_shop_cases.rb", "SHOP = #{{ "write" => w }.inspect}.freeze\nRUN = #{run.inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", \"Kept#weigh_in(item)\"]].freeze\n")
end
S = "public_send(*MSG)"

SEND = { "send" => ->(x) { "#{x}.public_send(*MSG)" }, "fold" => ->(x) { "[#{x}, :odd].inject(MSG.first)" }, "proc" => ->(x) { "MSG.first.to_proc.call(#{x}, :odd)" },
         "bind" => ->(x) { "Kernel.instance_method(:public_send).bind_call(#{x}, *MSG)" }, "enum" => ->(x) { "#{x}.enum_for(*MSG).each { }" } }
Z = ->(t) { { "config/initializers/z.rb" => t } }
WAYS = {
  "unload" => ["def go\n  plain\n  Rails.autoloaders.main.reload\n  X\nend", "FOUND.last.new", Z["FOUND = []\nRails.autoloaders.main.on_unload { |path, value, _| FOUND << value if path.size == 4 }\n"]],
  "load_named" => ["def go\n  plain\n  X\nend", "FOUND.last.new", Z["FOUND = []\nRails.autoloaders.main.on_load(\"Kept\") { |value, _| FOUND << value }\n"]],
  "trace" => ["def go\n  found = []\n  TracePoint.new(:call) { |t| found << t.self if t.path.end_with?(\"kept.rb\") }.enable { plain }\n  X\nend", "found.last", {}],
  "exit_value" => ["def mk = proc { return Kept.new }\ndef go\n  mk.call\nrescue LocalJumpError => e\n  X\nend", "e.exit_value", {}],
  "stop_result" => ["def go\n  e = Enumerator.new { |y| Kept.new }\n  e.next\nrescue StopIteration => e\n  X\nend", "e.result", {}],
  "uncaught" => ["def go\n  throw :none, Kept.new\nrescue UncaughtThrowError => e\n  X\nend", "e.value", {}],
  "reachable" => ["def go\n  one = Kept.new\n  one.plain_word\n  X\nend", "ObjectSpace.reachable_objects_from([one]).last", Z["require \"objspace\"\n"]],
  "unbound" => ["def go = X", "Kept.new.method(:me).unbind.bind(Kept.new).call", {}],
  "class_of" => ["def go\n  plain\n  X\nend", "Kernel.instance_method(:class).bind_call(HOLD.first).new", Z["HOLD = []\n"]]
}
WAYS.each { |w, (go, x, more)| SEND.each { |s, how| n "#{w}_#{s}", go.gsub("X", how[x]), more } }
