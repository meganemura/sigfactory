# frozen_string_literal: true

# Templates: who hands them their json, and the ways a template writes one. The check names the type where the class is wrong for `zbad`.
base = lambda do |template, more = {}|
  { "app/controllers/zpages_controller.rb" => "class ZpagesController < ActionController::Base\n  def show\n    @zlist = [\"a\", \"b\"]\n    @zorders = Order.all\n  end\nend\n",
    "app/views/zpages/show.json.jbuilder" => template }.merge(more)
end
see = ->(name) { "$zseen << #{name}; (#{name}.zbad rescue nil)" }
line = "json.zlines([\"a\"]) { |zx| #{see["zx"]} }\n"
partial = ->(text) { { "app/views/zpages/_line.json.jbuilder" => text } }
run = "$zout = ZpagesController.renderer.new.render(template: \"zpages/show\", formats: [:json], assigns: { zlist: [\"a\", \"b\"], zorders: Order.all }); warn $zout"
own = "  def zlines(list) = yield(7)\n"
[
  ["template control", base[line], run],
  ["template builder", base["json.zlines { |zx| $zseen << zx; zx.zbad 1 }\n"], run],
  ["template enumerator 2p", base["json.zlines([\"a\"].each_with_index) { |zx, zi| #{see["zi"]} }\n"], run],
  ["template enumerator", base["json.zlines([\"a\"].each_with_index) { |zx| #{see["zx"]} }\n"], run],
  ["template enumerator called right", base["json.zlines([\"a\"].each_with_index) { |zx| $zseen << zx; json.name zx.upcase }\n"], run],
  ["template enumerator split right", base["json.zlines([\"a\"].each_with_index.to_a) { |zx, zi| $zseen << zi; json.name zx.upcase; json.at zi + 1 }\n"], run],
  ["partial! passes json", base["json.partial! \"zpages/line\", zmore: 1\n", partial[line]], run],
  ["render partial own builder", base["render partial: \"zpages/line\", formats: [:json], locals: { json: Zjson.new }\n", partial[line].merge("app/services/zjson.rb" => "class Zjson < Jbuilder\n#{own}end\n")], run],
  ["render partial plain object", base["render partial: \"zpages/line\", formats: [:json], locals: { json: Zjson.new }\n", partial[line].merge("app/services/zjson.rb" => "class Zjson\n#{own}  def target! = \"\"\nend\n")], run],
  ["render shorthand json:", base["json = Zjson.new\nrender \"zpages/line\", json:\n", partial[line].merge("app/services/zjson.rb" => "class Zjson\n#{own}  def target! = \"\"\nend\n")], run],
  ["json written again", base["json = Zjson.new\n#{line}", "app/services/zjson.rb" => "class Zjson\n#{own}  def target! = \"\"\nend\n"], run],
  ["json a helper", base[line, "app/helpers/zjson_helper.rb" => "module ZjsonHelper\n  def json = Zjson.new\nend\n", "app/services/zjson.rb" => "class Zjson\n#{own}end\n"], run],
  ["module with key mixed in", base[line, "config/initializers/zjb.rb" => "require \"jbuilder/jbuilder_template\"\nmodule Zkeys\n#{own}end\nJbuilderTemplate.include(Zkeys)\n"], run],
  ["cache! block", base["json.cache!(\"k\") { |zx| $zseen << zx; zx.zlines([\"a\"].each_with_index) { |zy| #{see["zy"]} } if zx }\n"], run],
  ["relation", base["json.zlines(@zorders) { |zx| #{see["zx"]} }\n"], run],
  ["array! relation", base["json.array!(@zorders) { |zx| #{see["zx"]} }\n"], run],
  ["block param with default", base["json.zlines([\"a\"]) { |zx, zi = 3| #{see["zi"]} }\n"], run],
  ["idioms", base[<<~T, partial["json.id zorder.id\n"]], run],
    json.ignore_nil!
    json.key_format! camelize: :lower
    json.total @zorders.size
    json._links do
      json.self { json.href "/x" }
      json._more @zlist
    end
    json.Name "x"
    json.id 1
    json.class "x"
    json.method "x"
    json.format "x"
    json.type :a
    json.display true
    json.hash 3
    json.object_id 3
    json.freeze false
    json.tap 1
    json.then 1
    json.send 1
    json.test 1
    json.nested { |inner| inner.deep 1 }
    json.extract!({ a: 1 }, :a)
    json.set! "x", 1
    json.set!(:y) { json.z 1 }
    json.set! :names, @zlist
    json.orders @zorders, :id
    json.lines(@zorders) { |order| json.id order.id }
    json.pairs({ "a" => 1 }) { |name, count| json.set! name.upcase, count + 1 }
    json.names(@zlist) { |name| json.name name.upcase }
    json.numbers(@zlist.each_with_index.to_a) { |(name, at)| json.set! name.upcase, at + 1 }
    json.grouped(@zlist.group_by(&:size)) { |size, names| json.set! names.first.upcase, size + 1 }
    json.slices(@zlist.each_slice(2)) { |names| json.first names.first.upcase }
    json.maybe(nil) { |name| json.name name.upcase }
    json.one(@zorders, partial: "zpages/line", as: :zorder)
    json.child(@zorders.to_a.first, :id)
    json.list { json.child! { json.a 1 } }
    json.author { json.merge!({ "b" => 1 }) }
    json.none { json.null! }
    $zseen << 1
  T
  ["idioms ruby", { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    Jbuilder.encode do |json|\n      json.names([\"a\"]) { |name| json.name name.upcase }\n      json.(Struct.new(:a).new(1), :a)\n      json.array!([1]) if false\n    end\n    Jbuilder.new { |j| j.names([\"a\"]) { |name| j.name name.upcase } }.target!\n    $zseen << 1\n  end\nend\n" }, "Zprobe.new.run"],
]
