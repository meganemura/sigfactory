# frozen_string_literal: true

# The builder and the `json` of a partial, once a class below Jbuilder and a `json` key in a Hash take the types away.
probe = lambda do |call, extra = "", builder = "JbuilderTemplate.new(nil)"|
  { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    json = #{builder}\n    #{call}\n    nil\n  end\n\n  private\n\n  def note(zx)\n    $zseen << zx\n    nil\n  end\nend\n#{extra}" }
end
run = "Zprobe.new.run"
list = 'json.zlines(["a"]) { |zx| note(zx) }'
size = "def method_missing(key, *args, &block) = super(key, args.first.map(&:size), &block)"
init = ->(text) { { "config/initializers/zjb.rb" => "require \"jbuilder/jbuilder_template\"\n#{text}" } }
base = lambda do |template, more = {}|
  { "app/controllers/zpages_controller.rb" => "class ZpagesController < ActionController::Base\n  def show\n    @zlist = [\"a\", \"b\"]\n  end\nend\n",
    "app/views/zpages/show.json.jbuilder" => template,
    "app/views/zpages/_line.json.jbuilder" => "json.zlines([\"a\"]) { |zx| $zseen << zx; (zx.zbad rescue nil) }\n" }.merge(more)
end
page = "$zout = ZpagesController.renderer.new.render(template: \"zpages/show\", formats: [:json])"
plain = { "app/services/zjson.rb" => "class Zjson\n  def zlines(list) = yield(7)\n  def target! = \"\"\nend\n" }
own = plain.merge("app/helpers/zline_helper.rb" => "module ZlineHelper\n  def zline(json) = render(\"zpages/line\", json: json)\nend\n")
[
  ["control class", probe[list], run],
  ["enumerator", probe['json.zlines(["a"].each_with_index) { |zx, zi| note(zi) }'], run],
  ["subclass method_missing", probe[list, "class Zjson < Jbuilder\n  #{size}\nend\n", "Zjson.new"], run],
  ["template class opened, method_missing", probe[list].merge(init["class JbuilderTemplate\n  #{size}\nend\n"]), run],
  ["template class_eval method_missing", probe[list].merge(init["JbuilderTemplate.class_eval do\n  #{size}\nend\n"]), run],
  ["template prepend method_missing", probe[list].merge(init["module Zmiss\n  #{size}\nend\nJbuilderTemplate.prepend(Zmiss)\n"]), run],
  ["template define_method", probe[list].merge(init["JbuilderTemplate.define_method(:method_missing) { |key, *args, &block| set!(key, args.first.map(&:size), &block) }\n"]), run],
  ["template alias", probe[list].merge(init["class JbuilderTemplate\n  def zset(key, *args, &block) = set!(key, args.first.map(&:size), &block)\n  alias_method :method_missing, :zset\nend\n"]), run],
  ["template opened _blank?", probe[list].merge(init["class JbuilderTemplate\n  private def _blank?(value = @attributes) = ::Array === value || super\nend\n"]), run],
  ["clone of the class", probe[list, "", "Zjson.new(nil)"].merge(init["Zjson = JbuilderTemplate.clone\nZjson.class_eval do\n  #{size}\nend\n"]), run],
  ["template control", base["render \"zpages/line\", json: json\n"], page],
  ["locals json", base["render partial: \"zpages/line\", locals: { json: Zjson.new }\n", plain], page],
  ["locals merge", base["zdefaults = { zz: 1 }\nrender partial: \"zpages/line\", locals: zdefaults.merge(json: Zjson.new)\n", plain], page],
  ["locals index write", base["zall = {}\nzall[:json] = Zjson.new\nrender \"zpages/line\", zall\n", plain], page],
  ["as json", base["render partial: \"zpages/line\", object: Zjson.new, as: :json\n", plain], page],
  ["helper takes json", base["zline(Zjson.new)\n", own], page],
  ["block names json", base["Zjson.new.tap { |json| render \"zpages/line\", json: json }\n", plain], page],
  ["shorthand", base["json = Zjson.new\nrender \"zpages/line\", json:\n", plain], page],
  ["controller render", base["json.a 1\n", plain].merge("app/controllers/zpages_controller.rb" => "class ZpagesController < ActionController::Base\n  def zline = render_to_string(partial: \"zpages/line\", formats: [:json], locals: { json: Zjson.new })\nend\n"), "ZpagesController.renderer.new.render(template: \"zpages/show\", formats: [:json]); zc = ZpagesController.new; zc.request = ActionDispatch::TestRequest.create; zc.zline"],
]
