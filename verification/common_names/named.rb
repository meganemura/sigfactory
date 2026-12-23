# frozen_string_literal: true

# Which texts of an app count as naming a library, where an object of the
# library gives another kind of value by a common name. Asks AnswerTypes
# alone, with one row: a type is right only where the form cannot hold the
# object. Run with `ruby -Ilib` in a checkout that has AnswerTypes.
require "sigfactory/answer_types"
R=Sigfactory::UntypedAnswers::Row
def t(l,name,owner,tops,text,gives="other")
  types,=Sigfactory::AnswerTypes.of([R.new(name:,owner:,gives:,place:"x",tops:,bare:[])],{"app/models/a.rb"=>text}); puts "#{l}: #{types[name].inspect}"
end
N=[">","Nokogiri::XML::Searchable",["Nokogiri"]]
V=[">","Vips::Image",["Vips"]]
t "control named",*N,"def a(x) = Nokogiri::HTML5(x) > 'b'"
t "Nokogiri()",*N,"def a(x) = Nokogiri(x) > 'b'"
t "action text",*N,"def a(x) = x.body.fragment.source > 'b'"
t "css_select",*N,"def a(x) = css_select('ul').first > 'li'"
t "ImageProcessing::Vips",*V,"def a(x) = ImageProcessing::Vips.source(x).call(save: false) > 3"
t "handler lambda",*V,"Vips.on_load = ->(i) { i > 3 }\nA = 1"
t "handler lambda arg",*V,"Vips.on_load(->(i) { i > 3 })\nA = 1"
t "handler method",*V,"Vips.on_load(method(:x))\nA = 1"
t "handler self",*V,"Vips.register(self)\nA = 1"
t "block no params, self",*V,"Vips.configure { on_load { |i| i > 3 } }\nA = 1"
t "in def, dropped",*V,"def a\n  Vips.on_load(->(i) { i > 3 })\n  nil\nend"
t "block &",*V,"Vips.on_load(&method(:x))\nA = 1"
t "const_get",*V,"def a = Object.const_get('Vips')"
t "constantize",*V,"def a = 'Vips::Image'.constantize"
t "constantize computed",*V,"def a = \"V\#{'ips'}\".constantize"
t "apart top named", "to_i","ActiveSupport::OrderedOptions",["ActiveSupport"],"def a = ActiveSupport::OrderedOptions.new.to_i","apart"
t "apart by last name", "any?","Concurrent::Promise",["Concurrent"],"include Concurrent\ndef a = Promise.any?","apart"
t "subclass of a apart", "to_i","ActiveSupport::OrderedOptions",["ActiveSupport"],"def a = ActiveSupport::InheritableOptions.new.to_i","apart"
