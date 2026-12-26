# frozen_string_literal: true

# The name in the check is of a class at the top when the app boots, and of
# another value in the class, or in a module it takes, once a file has run.
KS = (1..10).map { "K#{_1}" }
SHOP = {
  "write" => {
    **KS.to_h { |name| ["app/models/#{name.downcase}.rb", "class #{name}\nend\n"] },
    "app/models/names.rb" => "module Names\n  class K8\n  end\nend\n",
    "app/models/gate.rb" => "class Gate\n#{(1..10).map { "  def take#{_1}(row)\n    raise TypeError unless K#{_1} === row\n\n    1\n  end\n" }.join}end\n",
    "lib/late_gate.rb" => "class Gate\n  K1 = Struct.new(:x)\n  K2 = Class.new\n  K3 = /1/\n  K4 = ->(_) { true }\n  K5 = 1\n  K6 = Data.define(:x)\n  K7, OTHER = Integer, 1\nend\nGate.include(Names)\nGate.class_eval(\"K9 = Struct.new(:x)\")\n"
  }
}.freeze
CASES = [
  *["a struct", "a class", "a pattern", "a lambda", "a number", "a data class", "one of two written at once", "one from a module", "one in a string of code"]
    .each_with_index.map { |title, at| ["CC a nearer constant, #{title}", nil, "1", "Gate#take#{at + 1}(row!)"] },
  ["CC no nearer constant, so the class is written", nil, "Instance[%w[K10 Object]]", "Gate#take10(row!)"]
].freeze
