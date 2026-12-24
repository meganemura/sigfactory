# frozen_string_literal: true

# A builder that the app changes: a def of a key, a subclass, a module mixed in, a body replaced.
probe = lambda do |call, extra = "", builder = "Jbuilder.new"|
  { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    json = #{builder}\n    #{call}\n    nil\n  end\n\n  private\n\n  def note(zx)\n    $zseen << zx\n    nil\n  end\nend\n#{extra}" }
end
run = "Zprobe.new.run"
list = 'json.zlines(["a"]) { |zx| note(zx) }'
init = ->(text) { { "config/initializers/zjb.rb" => "require \"jbuilder/jbuilder_template\"\n#{text}" } }
size = "  def method_missing(key, *args, &block) = super(key, args.first.map(&:size), &block)\n"
tmpl = "JbuilderTemplate.new(nil)"
own = "  def zlines(list) = yield(7)\n"
[
  ["control template class", probe[list, "", tmpl], run],
  ["key def class_eval", probe[list].merge(init["Jbuilder.class_eval do\n#{own}end\n"]), run],
  ["key def reopened", probe[list].merge(init["class Jbuilder\n#{own}end\n"]), run],
  ["key def on template only", probe[list, "", tmpl].merge(init["class JbuilderTemplate\n#{own}end\n"]), run],
  ["key in module included", probe[list, "", tmpl].merge(init["module Zkeys\n#{own}end\nJbuilderTemplate.include(Zkeys)\n"]), run],
  ["key in module prepended", probe[list, "", tmpl].merge(init["module Zkeys\n#{own}end\nJbuilderTemplate.prepend(Zkeys)\n"]), run],
  ["key module in app folder", probe[list, "module Zkeys\n#{own}end\n", tmpl].merge(init["Rails.application.config.to_prepare { JbuilderTemplate.include(Zkeys) }\n"]), run],
  ["key define_method", probe[list].merge(init["Jbuilder.define_method(:zlines) { |list, &block| block.call(7) }\n"]), run],
  ["key define_method each", probe[list].merge(init["%i[zlines zrows].each { |key| Jbuilder.define_method(key) { |list, &block| block.call(7) } }\n"]), run],
  ["key define_method computed", probe[list].merge(init["%w[lines rows].each { |key| Jbuilder.define_method(\"z\#{key}\") { |list, &block| block.call(7) } }\n"]), run],
  ["key singleton def", probe["def json.zlines(list) = yield(7)\n    #{list}"], run],
  ["key extend", probe["json.instance_eval { singleton_class } rescue nil\n    (class << json; include Zkeys; end)\n    #{list}", "module Zkeys\n#{own}end\n"], run],
  ["subclass def key", probe[list, "class Zjson < Jbuilder\n#{own}end\n", "[Jbuilder.new, Zjson.new].last"], run],
  ["subclass def key direct", probe[list, "class Zjson < Jbuilder\n#{own}end\n", "Zjson.new"], run],
  ["subclass _map_collection", probe[list, "class Zjson < Jbuilder\n  private def _map_collection(list) = [yield(7)]\nend\n", "Zjson.new"], run],
  ["subclass _scope", probe[list, "class Zjson < Jbuilder\n  private def _scope = [yield(7), 1].first\nend\n", "Zjson.new"], run],
  ["subclass method_missing", probe[list, "class Zjson < Jbuilder\n  def method_missing(key, *args, &block) = super(key, args.first.map(&:size), &block)\nend\n", "Zjson.new"], run],
  ["subclass set!", probe[list, "class Zjson < Jbuilder\n  def set!(key, value = [], *rest, &block) = super(key, value.map(&:size), *rest, &block)\nend\n", "Zjson.new"], run],
  ["prepended method_missing", probe[list].merge(init["Jbuilder.prepend(Module.new { def method_missing(key, *args, &block) = super(key, args.first.map(&:size), &block) })\n"]), run],
  ["prepended set!", probe[list].merge(init["Jbuilder.prepend(Module.new { def set!(key, value = [], *rest, &block) = super(key, value.map(&:size), *rest, &block) })\n"]), run],
  ["prepended set! named, template", probe[list, "", tmpl].merge(init["module Zset\n  def set!(key, value = [], *rest, &block) = super(key, value.map(&:size), *rest, &block)\nend\nJbuilderTemplate.prepend(Zset)\n"]), run],
  ["prepended _map_collection", probe[list, "", tmpl].merge(init["module Zset\n  def _map_collection(list) = [yield(7)]\nend\nJbuilderTemplate.prepend(Zset)\n"]), run],
  ["Array#map replaced", probe[list].merge("config/initializers/zjb.rb" => "module Zmap\n  def map = block_given? && first == \"a\" ? super { yield 7 } : super\nend\nArray.prepend(Zmap)\n"), run],
  ["builder rebuilt by yield self", probe["json.zlines { |zb| zb.zrows([\"a\"]) { |zx| note(zx) } }"], run],
  ["encode", probe["Jbuilder.encode { |zb| zb.zrows([\"a\"].each_with_index) { |zx| note(zx) } }"], run],
  ["send key", probe["json.__send__(:zlines, [\"a\"]) { |zx| note(zx) }; json.zlines"], run],
  ["block pass method", probe["json.zlines([\"a\"], &method(:note))"], run],
  ["block pass lambda pair", probe["json.zlines({ a: 1 }, &->(zx) { note(zx) })"], run],
  ["numbered hash", probe["json.zlines({ a: 1 }) { note(_1) }"], run],
  ["it hash", probe["json.zlines({ a: 1 }) { note(it) }"], run],
  ["numbered enumerator", probe["json.zlines([\"a\"].each_with_index) { note(_1) }"], run],
  ["Kernel names", probe["json.display([\"a\"]) { |zx| note(zx) }; json.format([\"a\"]) { |zx| note(zx) }; json.then { |zx| note(zx) }; json.tap { |zx| note(zx) }; json.id([\"a\"]); json.hash([1])"], run],
  ["partial options", probe["json.zlines([\"a\"], partial: \"x\", as: :y) { |zx| note(zx) }; json.zlines([\"a\"]) { |zx| note(zx) }"], run],
  ["array of arrays", probe["json.zlines([[1, \"b\"]]) { |zx| note(zx) }"], run],
  ["array of arrays 2p", probe["json.zlines([[1, \"b\"], [2]]) { |zx, zy| note(zy) }"], run],
  ["array of arrays 1p comma", probe["json.zlines([[1, \"b\"]]) { |zx,| note(zx) }"], run],
  ["key in module on the singleton", probe["(class << json; include ::Zkeys; end)\n    #{list}", "module Zkeys\n#{own}end\n"], run],
  ["key module from lib", probe[list, "", tmpl].merge("lib/zkeys.rb" => "module Zkeys\n#{own}end\n", "config/initializers/zjb.rb" => "require \"jbuilder/jbuilder_template\"\nrequire Rails.root.join(\"lib/zkeys\").to_s\nJbuilderTemplate.include(Zkeys)\n"), run],
  ["method_missing on the singleton", probe["(class << json; def method_missing(key, *args, &block) = super(key, args.first.map(&:size), &block); end)\n    #{list}"], run],
  ["method_missing in a mixed module", probe["(class << json; include ::Zkeys; end)\n    #{list}", "module Zkeys\n#{size}end\n"], run],
  ["method_missing reopened", probe[list].merge("config/initializers/zjb.rb" => "require \"jbuilder/jbuilder_template\"\nclass JbuilderTemplate\n#{size}end\n"), run],
  ["method_missing reopened, template", probe[list, "", tmpl].merge("config/initializers/zjb.rb" => "require \"jbuilder/jbuilder_template\"\nclass JbuilderTemplate\n#{size}end\n"), run],
  ["subclass method_missing, two", probe[list, "class Zjson < Jbuilder\n#{size}end\n", "[Jbuilder.new, Zjson.new].last"], run],
  ["subclass call", probe['json.(["a"]) { |zx| note(zx) }', "class Zjson < Jbuilder\n  def call(list, *rest, &block) = super(list.map(&:size), *rest, &block)\nend\n", "Zjson.new"], run],
  ["subclass _merge_block", probe["json.zlines { |zx| note(zx) }", "class Zjson < Jbuilder\n  private def _merge_block(key) = _scope { yield 7 }\nend\n", "Zjson.new"], run],
  ["subclass _blank?", probe["json.zlines([\"a\"]) { |zx| note(zx) }", "class Zjson < Jbuilder\n  private def _blank?(value = @attributes) = ::Array === value || super\nend\n", "Zjson.new"], run],
  ["map of a model replaced", probe["json.zlines(Order.all) { |zx| note(zx) }", ""].merge("app/models/order_listing.rb" => "class OrderListing < ApplicationRecord\nend\n"), run],
]
