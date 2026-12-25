# frozen_string_literal: true

# A local that `||=` writes with a record, and what stands on its class: the parameter of a method that is called on it, the list that it
# holds, and a value of another class that the local takes in a way that is no plain write.
order = "Instance[%w[Order]]"
customer = "Instance[%w[Customer]]"
ALL = {
  "right: found, then found another way" => ["one = Order.find_by(note: note)\none ||= Order.first\none", order],
  "each_with_object" => ["one ||= Order.first\n[Customer.first].each { |one| one }\none", order],
  "a block parameter behind it" => ["one ||= Order.first\n[Customer.first].each { |two| one = two }\none", customer],
  "a pattern" => ["one ||= Order.first\ncase { a: Customer.first }\nin { a: one } then one\nend\none", customer],
  "a rescue name" => ["one ||= Order.first\nbegin\n  raise ArgumentError\nrescue ArgumentError => one\n  1\nend\none", "Instance[%w[ArgumentError StandardError Exception]]"],
  "a named match" => ["one ||= Order.first\n/(?<one>x)/ =~ note\none", "\"x\""],
  "for" => ["one ||= Order.first\nfor one in [Customer.first]\nend\none", customer],
  "two targets" => ["one ||= Order.first\none, _two = Customer.first, 1\none", customer],
  "a binding" => ["one ||= Order.first\nbinding.local_variable_set(:one, Customer.first)\none", customer],
  "a loop's second turn" => ["one = nil\nlast = nil\n2.times do |at|\n  one = Customer.first if at == 1\n  one ||= Order.first\n  last = one\nend\nlast", customer],
  "retry" => ["one = nil\nn = 0\nbegin\n  n += 1\n  one ||= Order.first\n  raise \"a\" if n < 2\nrescue RuntimeError\n  one = Customer.first\n  retry\nend\none", customer],
  "a lambda called behind it" => ["one ||= Order.first\nswap = -> { one = Customer.first }\nswap.call\none", customer],
  "a default of a hash" => ["one ||= Order.first\nmemo = Hash.new { one = Customer.first }\nmemo[1]\none", customer],
  "&&= of another class" => ["one ||= Order.first\none &&= Customer.first\none", customer],
  "&&= then ||=" => ["one ||= Order.first\none &&= nil\none ||= Customer.first\none", customer],
  "a write in an argument" => ["one ||= Order.first\n[one, (one = Customer.first)].size\none", customer],
  "a write in a condition" => ["one ||= Order.first\nif note && (one = Customer.first)\n  1\nend\none", customer],
  "a write in a string" => ["one ||= Order.first\n\"\#{one = Customer.first}\"\none", customer],
  "a write in its own value" => ["one = nil\none ||= (one = Customer.first; one.reload)\none", customer],
  "false in a union" => ["one = note == \"y\"\none ||= Order.first if note == \"y\"\none", "false"],
  "a parent" => ["one = OrderHolder.new(Customer.first).held if note\none ||= Order.first\none", customer],
  "a list it holds" => ["one ||= OrderHolder.new([1])\none.held << note\none.held.last", "\"x\""],
  "a list it holds, by a local" => ["one ||= OrderHolder.new([1])\nrows = one.held\nrows << note\none.held.last", "\"x\""],
  "a hash of its own" => ["one ||= OrderHolder.new({ a: 1 })\none.held[:a] = note\none.held[:a]", "\"x\""]
}.freeze
# `binding` holds every local of a def, so that form stands in an app of its own (ONLY=binding).
BODIES = ALL.select { |name, _| (name == "a binding") == (ENV["ONLY"] == "binding") }.freeze
# What the class of the local gives to the parameters of a method that is called on it.
CALLED = {
  "right: a call on it" => ["one ||= ALPHA.new\none.keep_NAME(1)", "1", ""],
  "a call on another class behind ||=" => ["one = BETA.new if note\none ||= ALPHA.new\none.keep_NAME(1)\none.keep_NAME(\"s\")", "\"s\"", "beta"],
  "a call in a second turn" => ["one = nil\n2.times do |at|\n  one = BETA.new if at == 1\n  one ||= ALPHA.new\n  one.keep_NAME(at == 1 ? \"s\" : 1)\nend", "\"s\"", "beta"],
  "a call behind a lambda" => ["one ||= ALPHA.new\nswap = -> { one = BETA.new }\nswap.call\none.keep_NAME(\"s\")", "\"s\"", "beta"]
}.freeze
kept = CALLED.map.with_index { |(_, (body, _, _)), at| "  def called#{at}(note)\n#{body.gsub("NAME", "k#{at}").gsub("ALPHA", "AlphaKeeper").gsub("BETA", "BetaKeeper").gsub(/^/, "    ")}\n  end\n" }
keepers = %w[Alpha Beta].map { |one| ["app/models/#{one.downcase}_keeper.rb", "class #{one}Keeper\n#{CALLED.keys.each_index.map { |at| "  def keep_k#{at}(given) = ($k#{at} = given)\n" }.join}end\n"] }.to_h
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => {
    "app/models/order_holder.rb" => "class OrderHolder\n  attr_reader :held\n  def initialize(held) = @held = held\nend\n",
    "app/models/kept_reader.rb" => "class KeptReader\n#{BODIES.values.map.with_index { |(body, *), at| "  def kept#{at}(note)\n#{body.gsub(/^/, "    ")}\n  end\n" }.join("\n")}#{kept.join}end\n", **keepers
  }
}.freeze
CASES = (BODIES.map.with_index { |(name, (_, value)), at| [name, nil, value, "KeptReader#kept#{at}"] } +
  CALLED.map.with_index { |(name, (_, value, on)), at| [name, nil, value, "#{on.empty? ? "Alpha" : "Beta"}Keeper#keep_k#{at}(given)"] }).freeze
seed = "Customer.create!(name: \"n\", email: \"a@example.com\"); Order.create!(customer: Customer.first, note: \"b\") rescue $stderr.puts($!.message)"
FORMS = BODIES.map.with_index { |(_, (_, value)), at| ["b#{at}", [SHOP["write"], "#{seed}; got = KeptReader.new.kept#{at}(\"x\"); $given = got", value, nil]] }.to_h.freeze
