# frozen_string_literal: true

# A send takes a parameter's name, every caller in the texts writes a symbol
# there, and Ruby or a library calls the method with another one. So the send
# reaches the private method `held_k0` with a value that no text shows, and
# the parameter `item` has no type that the texts settle. In the booted shop
# each form gives :odd. One shop a form (`ONLY` picks one, `NAMES=1` lists
# them). Run with bin/probe.
FORMS = {
  "the constructor, by new" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def initialize(target) = send(target, :odd)\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new(:one)\n  def b = Ck0.new([\"held\", \"k0\"].join(\"_\").to_sym)\nend\n"},
  "the constructor, by new of a class in hand" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def initialize(target) = send(target, :odd)\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def b(name) = Ck0.new(name)\nend\n"},
  "an assignment" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  include ActiveModel::Model\n  def relay=(target)\n    send(target, :odd)\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.relay = :size\n  def b(given) = Ck0.new(given)\nend\n"},
  "an assignment by or-write" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  include ActiveModel::Model\n  def relay=(target)\n    send(target, :odd)\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.relay = :size\n  def b(name) = Ck0.new(relay: name)\nend\n"},
  "write, by a stream" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def write(target)\n    send(target, :odd)\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.write(:size)\n  def b(name)\n    old = $stdout\n    kept = Ck0.new\n    $stdout = kept\n    print(name)\n    kept\n  ensure\n    $stdout = old\n  end\nend\n"},
  "call, by a yield of a method object" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def call(target) = send(target, :odd)\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.call(:size)\n  def b(name) = Ck0.new.tap { |c| c.(name) }\nend\n"},
  "call, by to_proc" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def call(target) = send(target, :odd)\n  def to_proc = proc { |x| call(x) }\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.call(:size)\n  def b(name)\n    c = Ck0.new\n    [name].each(&c)\n    c\n  end\nend\n"},
  "call, by a composition" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def call(target) = send(target, :odd)\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.call(:size)\n  def b(name)\n    c = Ck0.new\n    (:itself.to_proc >> c).call(name)\n    c\n  end\nend\n"},
  "===, by grep" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def ===(target)\n    send(target, :odd)\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new === :size\n  def b(name)\n    c = Ck0.new\n    [name].grep(c)\n    c\n  end\nend\n"},
  "default, by a Hash" => {"app/models/ck0.rb" => "class Ck0 < Hash\n  def one = held_k0(1)\n  def default(target) = send(target, :odd)\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.default(:size)\n  def b(name) = Ck0.new.tap { |c| c[name] }\nend\n"},
  "==, by include?" => {"app/models/ck0.rb" => "class Ck0\n  def one = held_k0(1)\n  def ==(target)\n    send(target, :odd) if target.is_a?(Symbol)\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new == :size\n  def b(name) = Ck0.new.tap { |c| [c].include?(name) }\nend\n"},
  "perform, by a job" => {"app/models/ck0.rb" => "class Ck0 < ActiveJob::Base\n  def one = held_k0(1)\n  def perform(target)\n    send(target, :odd)\n    self\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  def a = Ck0.new.perform(:size)\n  def b(name) = Ck0.new(name).tap(&:perform_now)\nend\n"},
  "validate_each, by a validator" => {"app/models/ck0.rb" => "class Ck0 < ActiveModel::EachValidator\n  def one = held_k0(1)\n  def validate_each(record, target, value)\n    send(target, :odd)\n  end\n\n  attr_reader :kept\n\n  private\n\n  def held_k0(item) = @kept = item\nend\n", "app/models/go.rb" => "class Go\n  include ActiveModel::Model\n  attr_accessor :size\n  def a = Ck0.new(attributes: [:size]).validate_each(nil, :size, 1)\nend\nclass Form\n  def self.build(name) = Class.new { include ActiveModel::Validations; define_method(name) { 1 }; def self.name = \"X\" }\nend\n"}
}.freeze
if ENV["NAMES"]
  puts FORMS.keys
  exit
end
ONLY = ENV.fetch("ONLY", FORMS.keys.first)
SHOP = { "write" => FORMS.fetch(ONLY) }.freeze
CASES = [[ONLY, nil, ":odd", "Ck0#held_k0(item)"]].freeze
