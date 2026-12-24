# frozen_string_literal: true

# What the block of a key gets, by the value handed to Jbuilder.
probe = lambda do |call, extra = "", builder = "Jbuilder.new"|
  { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    json = #{builder}\n    #{call}\n    nil\n  end\n\n  private\n\n  def note(zx)\n    $zseen << zx\n    nil\n  end\nend\n#{extra}" }
end
run = "Zprobe.new.run"
one = ->(name, list, extra = "") { [name, probe["json.zlines(#{list}) { |zx| note(zx) }", extra], run] }
two = ->(name, list) { [name, probe["json.zlines(#{list}) { |zx, zi| note(zi) }"], run] }
[
  one["control list", '["a", "b"]'],
  ["control builder", probe["json.zlines { |zx| note(zx) }"], run],
  one["each_with_index", '["a", "b"].each_with_index'], two["each_with_index 2p", '["a", "b"].each_with_index'],
  one["hash", "{ a: 1 }"], two["hash 2p", "{ a: 1 }"],
  one["with_index(1)", '["a", "b"].each.with_index(1)'], one["each_with_object", '["a", "b"].each_with_object(3)'],
  two["each_with_object 2p", '["a", "b"].each_with_object(3)'],
  one["struct", "Zpair.new(1)", "Zpair = Struct.new(:a)\n"], one["set", "Set[1, 2]"], one["range", "(1..2)"], one["times", "3.times"],
  two["zip 2p", '["a"].zip([1])'], two["zip short 2p", '["a", "b"].zip([1])'],
  one["group_by", '["a"].group_by(&:size)'],
  one["relation", "Order.all"], one["find_each", "Order.find_each"], one["in_batches", "Order.in_batches"], one["lazy", '["a"].lazy'],
  one["select enum of hash", "{ a: 1 }.select"], one["each_pair", "{ a: 1 }.each_pair"], one["reject enum of hash", "{ a: 1 }.reject"], one["any enum", "{ a: 1 }.filter_map"],
  one["nil or list", "(rand > 2 ? nil : [\"a\"])"],
  one["own map", "Zlist.new", "class Zlist\n  include Enumerable\n  def each\n    yield 1\n  end\n  def map = [yield(\"s\")]\nend\n"],
  one["each yields two", "Zlist.new", "class Zlist\n  include Enumerable\n  def each\n    yield 1, \"b\"\n  end\nend\n"],
  one["array subclass own map", "Zlist.new([1])", "class Zlist < Array\n  def map = [yield(\"s\")]\nend\n"],
  ["array singleton map", probe["zl = [1]; def zl.map = [yield(\"s\")]; json.zlines(zl) { |zx| note(zx) }"], run],
  ["set! enumerator", probe['json.set!(:zk, ["a"].each_with_index) { |zx| note(zx) }'], run],
  ["array! enumerator", probe['json.array!(["a"].each_with_index) { |zx| note(zx) }'], run],
  ["call enumerator", probe['json.call(["a"].each_with_index) { |zx| note(zx) }'], run],
  ["dot paren list", probe['json.(["a"]) { |zx| note(zx) }'], run],
  ["set! list", probe['json.set!(:zk, ["a"]) { |zx| note(zx) }'], run],
  ["set! builder", probe['json.set!(:zk) { |zx| note(zx) }'], run],
  ["BLANK", probe['json.zlines(Jbuilder.const_get(:BLANK)) { |zx| note(zx) }'], run],
  two["hash.select 2p", "{ a: 1 }.select"], two["hash.each 2p", "{ a: 1 }.each"], two["map.with_index 2p", '["a"].map.with_index'],
  two["pairs stored as array 2p", '["a"].each_with_index.to_a'], one["relation", "Order.all"], one["find_each", "Order.find_each"], one["in_batches", "Order.in_batches"],
  one["where chain", "Order.where(status: \"pending\").order(:id)"], one["association", "Customer.first.orders"], one["pluck", "Order.pluck(:id)"], two["pluck two 2p", "Order.pluck(:id, :status)"],
  one["group count", "Order.group(:status).count"], two["group count 2p", "Order.group(:status).count"],
  one["own each yields two, typed", "Zlist.new", "class Zlist\n  include Enumerable\n  def each\n    yield 1, \"b\"\n  end\nend\n"],
  one["map of a relation's enumerator", "Order.all.each_slice(1)"], two["slices 2p", "[1, 2].each_slice(2)"], two["slices short 2p", "[1, 2, 3].each_slice(2)"],
]
