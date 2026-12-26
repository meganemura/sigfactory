# Small Ruby programs that try to break the wire-algebra claims.
# A claim that a default JSON.parse returns only JSON values is tested
# here; a run can refute it and cannot adopt a type.
#
#   ruby verification/research/grok47high-wire-algebra/attack.rb

require "json"
require "ostruct"
require "stringio"

JSON_CLASSES = [NilClass, TrueClass, FalseClass, Integer, Float, String, Array, Hash].freeze

def json_value?(value)
  case value
  when Hash
    value.all? { |k, v| k.is_a?(String) && json_value?(v) }
  when Array
    value.all? { |v| json_value?(v) }
  else
    JSON_CLASSES.any? { |klass| value.instance_of?(klass) } || value.nil? || value == true || value == false
  end
end

def report(name, broke, detail)
  puts "#{broke ? "BROKE" : "stood"}\t#{name}\t#{detail}"
end

# Default parse of nested JSON stays inside the JSON classes.
parsed = JSON.parse('{"a":[1, true, null, "x", 1.5], "b":{"c":[]}}')
report("default JSON.parse stays JSON", !json_value?(parsed), parsed.class)

# create_additions can revive a class named in the text. json 3 dropped
# the keyword; json 2, locked by three of the four applications, still
# has it. JSON.load is the older door.
class WireUser
  def self.json_create(_hash)
    new
  end
end
begin
  revived = JSON.parse('{"json_class":"WireUser"}', create_additions: true)
  report("JSON.parse create_additions", !json_value?(revived), revived.class)
rescue ArgumentError => e
  report("JSON.parse create_additions keyword", false, "json #{JSON::VERSION}: #{e.message}")
end
loaded = JSON.load('{"json_class":"WireUser"}')
report("JSON.load default revive", !json_value?(loaded), loaded.class)
if Gem.loaded_specs["json"] && JSON::VERSION.start_with?("2.")
  revived2 = JSON.parse('{"json_class":"WireUser"}', create_additions: true)
  report("json 2 create_additions", !json_value?(revived2), revived2.class)
end

# object_class replaces Hash.
custom = JSON.parse('{"a":1}', object_class: OpenStruct)
report("JSON.parse object_class", !json_value?(custom), custom.class)

# The application can write a non-JSON object into a parsed hash.
mutated = JSON.parse('{"a":1}')
mutated["user"] = WireUser.new
report("mutate parsed hash with an app object", !json_value?(mutated), mutated["user"].class)

# symbolize_names keeps JSON values and changes keys to symbols.
sym = JSON.parse('{"a":1}', symbolize_names: true)
keys_are_strings = sym.keys.all?(String)
report("JSON.parse symbolize_names keeps string keys", !keys_are_strings, sym.keys.first.class)

# Integer conversion of a String returns Integer; of an Array it raises.
report("String#to_i returns Integer", !("12".to_i.is_a?(Integer)), "12".to_i.class)
begin
  [12].to_i
  report("Array#to_i", true, "returned")
rescue NoMethodError => e
  report("Array#to_i raises", false, e.class)
end

# A params-like hash can hold an uploaded file or an Integer from a JSON body.
uploaded = StringIO.new("x")
params = { "id" => "9", "n" => 3, "ok" => true, "file" => uploaded, "nested" => { "q" => "z" } }
wide = params.values.map(&:class)
only_string_array_hash_nil = params.values.all? { |v| v.nil? || v.is_a?(String) || v.is_a?(Array) || v.is_a?(Hash) }
report("params values are only String|Array|Hash|nil", !only_string_array_hash_nil, wide.inspect)

# Cache returns whatever was stored, including an application object.
cache = {}
cache["k"] = WireUser.new
report("cache read of an app object", !json_value?(cache["k"]), cache["k"].class)

# A fetch block type is not the type of a later read if another write used the key.
cache["stories"] = ["ok"]
cache["stories"] = WireUser.new
report("cache key written twice with two classes", cache["stories"].is_a?(WireUser), cache["stories"].class)
