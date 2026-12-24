# frozen_string_literal: true

# The keys that a text gives, form by form, and whether RBS reads a method of each name.
#
#   CHECKOUT=<sigfactory> bundle exec ruby names.rb
require "rbs"
require "#{ENV.fetch("CHECKOUT")}/lib/sigfactory/names/builder_keys"

WORDS = %w[if end class self nil true false def untyped type void bool bot top instance interface module include extend prepend alias private public in out singleton use as return initialize_copy].freeze
TEXTS = [
  "json.a 1", "json&.b 1", "json._links { }", "json.call(1)", "json.partial! 'x'", "json.x? 1", "json.y = 1", "json.set!(:zz, 1)", "json.a { |j| j.b { |k| k.c 1 } }",
  "json.a(list) { |j| j.b }", "Jbuilder.encode { |x| x.deep 1 }", "Jbuilder.new.tap { |x| x.deep }", "json.method_missing(:a)", "json.instance_exec { }", "json.array!(@x) { |json| json.b }",
  "json.send(:x)", "json.__id__", "json.a do json.b end", "json.a((json.b; 1))", *WORDS.map { "json.#{_1} 1" }
].freeze
TEXTS.each do |text|
  names = Sigfactory::BuilderKeys.of(text)
  unread = names.reject { |name| RBS::Parser.parse_signature("class A\n  def #{name}: () { (self) -> untyped } -> untyped\nend\n").last[0].members[0].then { _1.name == name.to_sym && _1.kind == :instance } }
  puts "#{text.ljust(36)} #{names.inspect}#{" NOT READ: #{unread.inspect}" unless unread.empty?}"
end
