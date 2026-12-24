# frozen_string_literal: true

# Texts where `prepend` puts a module ahead of a class, for ListPrepends, which must leave the word as
# it stands. Ruby runs each one first: `mixed` says that Order#total gives Late's 1. Run with
# `ruby -I<checkout>/lib list_prepends.rb` in the bundle of the checkout.
require "prism"
require "set"
require "ostruct"
require "active_support/all"
require "sigfactory/list_prepends"

TEXTS = {
  "right, a class" => "Order.prepend(Late)",
  "a list by its reader on an OpenStruct" => "OpenStruct.new(lines: Order).lines.prepend(Late)",
  "a value of a Hash's reader" => "ActiveSupport::OrderedOptions.new.tap { _1[:lines] = Order }.lines.prepend(Late)",
  "a value of the settings" => "ActiveSupport::OrderedOptions.new.tap { |all| all.values = Order }.values.prepend(Late)",
  "a member of a Struct" => "Struct.new(*%w[lines]).new(Order).lines.prepend(Late)",
  "a member of a Struct by a symbol" => "Struct.new(:lines).new(Order).lines.prepend(Late)",
  "a member of a Data by keywords" => "Data.define(:\"lines\").new(lines: Order).lines.prepend(Late)",
  "keywords that hold nothing" => "none = {}\nOrder.prepend(Late, **none)",
  "keywords that hold nothing, spelled" => "Order.prepend(Late, **{})",
  "a splat of nothing" => "Order.prepend(Late, *[])",
  "a break out of a list" => "[1].map { break Order }.prepend(Late)",
  "a break out of a list, in a local" => "found = [1].map { break Order }\nfound.prepend(Late)",
  "a break out of a sort" => "[1, 2].sort_by { |_| break(Order) }.prepend(Late)",
  "a break through a name" => "[1].filter_map do |each|\n  break Order if each\nend.prepend(Late)",
  "a local that a rescue writes" => "found = []\nbegin\n  raise Order.new.extend(Module.new) rescue nil\nend\nfound = Order if found.empty?\nfound.prepend(Late)",
  "a local that a pattern writes" => "found = []\ncase { a: Order }\nin { a: found }\nend\nfound.prepend(Late)",
  "a local that a regexp writes" => "found = [\"a\"]\nfor found in [Order] do end\nfound.prepend(Late)",
  "a local that a rescue names" => "found = []\nkind = Class.new(StandardError) { def exception(*) = self; def prepend(given) = Order.prepend(given) }\nbegin\n  raise kind.new\nrescue => found\nend\nfound.prepend(Late)",
  "a list by safe navigation" => "nil&.to_a.then { Order }.prepend(Late)",
  "a block's own list" => "[Order].each { |found| found.prepend(Late) }",
  "a frozen class" => "Order.dup.prepend(Late)\nOrder.prepend(Late)",
  "a class dug out" => "[Order].freeze.dup.first.prepend(Late)",
  "a list with its own prepend" => "Order.singleton_class.define_method(:to_a) { self }\nOrder.to_a.prepend(Late)",
  "a list with its own reader by a string" => "Order.singleton_class.define_method(\"to\" + \"_a\") { self }\nOrder.to_a.prepend(Late)",
  "a list from a delegate" => "Object.new.tap { |one| one.define_singleton_method(:method_missing) { |*| Order } }.lines.prepend(Late)",
  "the same word by an ivar" => "@found = [Order]\n@found.sum(nil) { |one| break one }.prepend(Late)",
  "a then" => "[1].flatten.then { Order }.prepend(Late)",
  "keys of a Module" => "Struct.new(:a).new(Order).values.first.prepend(Late)",
  "a parameter with a default" => "->(found = []) { found.prepend(Late) }.call(Order)",
  "a block's parameter after a list" => "found = []\n[Order].each { |one; found| found = one; found.prepend(Late) }",
  "a rescued value" => "found = [1].map { raise \"x\" } rescue Order\nfound.prepend(Late)",
  "a rescued value, in parentheses" => "([1].map { raise \"x\" } rescue Order).prepend(Late)",
  "a local by the and" => "found = [] and found = Order\nfound.prepend(Late)",
  "a throw" => "catch(:a) { [1].map { throw :a, Order } }.prepend(Late)",
  "a multiple write" => "found = []\nfound, = Order, 1\nfound.prepend(Late)"
}.freeze
TEXTS.each do |name, text|
  code = "class Order\n  def total = \"a\"\nend\nmodule Late\n  def total = 1\nend\n#{text}\n"
  reader, writer = IO.pipe
  pid = fork do
    reader.close
    $stderr.reopen(File::NULL)
    Object.class_eval(code) rescue nil
    writer.write(Order.new.total == 1 ? "mixed" : "plain")
    writer.close
    exit!(0)
  end
  writer.close
  ran = reader.read
  Process.wait(pid)
  files = { "a.rb" => code }
  taken = !Sigfactory::ListPrepends.new(files).plain(files).fetch("a.rb").match?(/\bprepend\b/)
  taken ||= Sigfactory::ListPrepends.new(files).plain(files).fetch("a.rb").scan(/\bprepend\b/).size < code.scan(/\bprepend\b/).size
  puts "#{ran == "mixed" && taken ? "WRONG" : "right"}  #{ran.empty? ? "raised" : ran}, #{taken ? "taken for a list" : "kept"}  #{name}"
end
