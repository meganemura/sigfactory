# frozen_string_literal: true

# Which symbols come back as themselves when a record with that key is written
# as RBS and read again.
#
#   ruby keys.rb      in sigfactory's bundle
require "rbs"
KEYS = [:id, :Id, :A, :_x, :a1, :a_b, :if, :nil, :true, :self, :void, :untyped, :type, :interface, :class, :def, :end, :in, :out, :bool, :top, :bot, :instance, :singleton, :unchecked, :private, :attr_reader, :alias, :use, :as, :module, :a?, :a!, :A?, :"a=", :+, :[], :[]=, :!, :"!=", :<=>, :===, :`, :-@, :"first-name", :"a b", :"", :"1", :"1a", :é, :"日本", :"a\nb", :"a\"b", :"a'b", :"a\\b", :"a\#{b}", :"\#$x", :"\#@x", :$x, :@x, :@@x, :"a:b", :"a::b", :"a.b", :"\e", :"\u0001", :"a/b", :"data-id", :"\t", :"a\\n", :"😀", :"\u00a0", :"a\u200b"]
int = RBS::Parser.parse_type("::Integer")
bad = KEYS.reject do |k|
  t = RBS::Types::Record.new(all_fields: { k => [int, true] }, location: nil)
  back = RBS::Parser.parse_type(t.to_s, require_eof: true) rescue (puts "#{k.inspect}: #{t}: #{$!.message[0, 80]}"; next false)
  ok = back.all_fields.keys == [k] && back.to_s == t.to_s
  puts "#{k.inspect}: #{t} reads as #{back.all_fields.keys.inspect}" unless ok
  ok
end
puts "#{KEYS.size} keys, #{bad.size} do not read back"
naive = KEYS.reject { |k| (RBS::Parser.parse_type("{ #{k}: ::Integer }", require_eof: true).all_fields.keys == [k]) rescue false }
puts "written as `key: `, #{naive.size} fail: #{naive.inspect}"
