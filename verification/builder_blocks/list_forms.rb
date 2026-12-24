# frozen_string_literal: true

# What a list of each class gives the block, and lists whose `map` and `each` differ.
probe = lambda do |call, extra = "", builder = "Jbuilder.new"|
  { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    json = #{builder}\n    #{call}\n    nil\n  end\n\n  private\n\n  def note(zx)\n    $zseen << zx\n    nil\n  end\nend\n#{extra}" }
end
run = "Zprobe.new.run"
one = ->(name, list, extra = "") { [name, probe["json.zlines(#{list}) { |zx| note(zx) }", extra], run] }
two = ->(name, list) { [name, probe["json.zlines(#{list}) { |zx, zi| note(zi) }"], run] }
[
  one["control relation", "Order.all"], one["control list", '["a"]'], one["hash", "{ a: 1 }"], two["hash 2p", "{ a: 1 }"],
  two["each_with_index 2p", '["a", "b"].each_with_index'], one["each_with_index", '["a", "b"].each_with_index'], two["each_with_object 2p", '["a", "b"].each_with_object(3)'],
  two["hash.select 2p", "{ a: 1 }.select"], one["find_each", "Order.find_each"], one["in_batches", "Order.in_batches"], one["where chain", "Order.where(status: \"pending\").order(:id)"],
  one["range", "(1..2)"], one["set", "Set[1]"], one["struct", "Zpair.new(1)", "Zpair = Struct.new(:a)\n"], one["group count", "Order.group(:status).count"],
  one["grouped relation", "Order.group(:status)"], one["params each", "ActionController::Parameters.new(a: 1).permit(:a)"], one["errors", "Order.new.tap(&:valid?).errors"], one["flash", "ActionDispatch::Flash::FlashHash.new({ \"a\" => 1 })"],
  one["cookies like", "Rails.root.each_filename"], one["pathname", "Rails.root.children.first(1)"], one["dir", "Dir.new(\"config\")"], one["io", "File.open(\"config.ru\")"], one["string lines", "\"a\\nb\".each_line"], one["env", "ENV"],
  ["module Array map alias", probe['json.zlines(["a"]) { |zx| note(zx) }'].merge("config/initializers/zjb.rb" => "class Array\n  alias_method :zold, :collect\n  alias_method :map, :zpick rescue nil\n  def zpick = [yield(7)]\n  alias_method :map, :zpick\nend\n"), run],
  ["map delegated", probe['json.zlines(Zlist.new) { |zx| note(zx) }', "class Zlist\n  include Enumerable\n  delegate :map, to: :numbers\n  def numbers = [1]\n  def each\n    yield \"a\"\n  end\nend\n"], run],
  ["each and map of a hand written class", probe['json.zlines(Zlist.new) { |zx| note(zx) }', "class Zlist\n  include Enumerable\n  def each\n    yield \"a\"\n  end\n  alias map each_entry\nend\n"], run],
  ["Errors#each, Active Model", probe['json.zlines(Order.new.errors) { |zx| note(zx) }'], run],
]
