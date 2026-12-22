# What Jbuilder hands a block, for calls a rule could take for "an element of
# the list" or "the builder", run on the real gem and through the real handler.
#
#   GEM_PATH=<gems with jbuilder and actionview> ruby ruby_forms.rb
require "active_support/all"
require "action_view"
require "jbuilder"
require "jbuilder/jbuilder_template"
ActionView::Template.register_template_handler :jbuilder, JbuilderHandler
say = ->(x) { Jbuilder === x ? "the builder" : x.inspect }
def b = JbuilderTemplate.new(nil)
row = ->(name, &body) { got = []; begin; body.call(got); rescue Exception => e; got << e.class; end; puts "#{name.ljust(62)} #{got.map(&say).join(" | ")}" }

puts "#{RUBY_DESCRIPTION}, jbuilder #{Gem.loaded_specs["jbuilder"].version}"
h = { a: 1 }
row.("k([[1, 2]]) { |x| }") { |s| b.k([[1, 2]]) { |x| s << x } }
row.("k([[1, 2]]) { |x,| }, a trailing comma") { |s| b.k([[1, 2]]) { |x,| s << x } }
row.("k([[1, 2]]) { _1 }") { |s| b.k([[1, 2]]) { s << _1 } }
row.("k([[1, 2]]) { _1; _2 }") { |s| b.k([[1, 2]]) { s << _1 << _2 } }
row.("k([[1, 2]]) { it }") { |s| b.k([[1, 2]]) { s << it } }
row.("k(**h) { |x| }, h holds a key") { |s| b.k(**h) { |x| s << x } }
row.("k(**{}) { |x| }") { |s| b.k(**{}) { |x| s << x } }
row.("k([1], **h) { |x| }") { |s| b.k([1], **h) { |x| s << x } }
row.("set!(:k, **h) { |x| }") { |s| b.set!(:k, **h) { |x| s << x } }
row.("k(builder) { |x| }") { |s| b.k(Jbuilder.new { _1.z 1 }) { |x| s << x } }
class Loud < Array; def map = super { |x| yield x.to_s }; end
row.("k(an Array subclass with its own map) { |x| }") { |s| b.k(Loud[1]) { |x| s << x } }
class Page; def initialize(a) = @a = a; def to_ary = @a; def map = @a.map { yield [_1, :meta] }; end
row.("k(an object with to_ary and its own map) { |x| }") { |s| b.k(Page.new([1])) { |x| s << x } }
one = [1]; def one.map = yield(:own)
row.("k(an array with a singleton map) { |x| }") { |s| b.k(one) { |x| s << x } }
row.("public_send(:k, [1]) { |x| }, a key named public_send") { |s| b.public_send(:k, [1]) { |x| s << x } }
row.("public_send([1]) { |x| }") { |s| b.public_send([1]) { |x| s << x } }
row.("__send__(:k, [1]) { |x| }") { |s| b.__send__(:k, [1]) { |x| s << x } }
row.("__send__(:array!, [1]) { |x| }") { |s| b.__send__(:array!, [1]) { |x| s << x } }
row.("instance_exec([1]) { |x| }") { |s| b.instance_exec([1]) { |x| s << x } }
module Ext; def tags(list) = yield(list.size); end
JbuilderTemplate.include(Ext)
row.("tags([5]) { |x| }, a module included in the class") { |s| b.tags([5]) { |x| s << x } }
j = b; class << j; def users(list) = yield(list.size); end
row.("users([5]) { |x| }, a def on the one builder") { |s| j.users([5]) { |x| s << x } }

# What `json` is at the top of a template, by the way it is rendered.
puts
files = {
  "books/show.json.jbuilder" => "KIND << json; json.a 1",
  "books/_book.json.jbuilder" => "KIND << json; json.a 1",
  "books/by_partial.json.jbuilder" => "json.partial! 'books/book'",
  "books/by_template.json.jbuilder" => "json.partial! template: 'books/show'",
  "books/by_json.json.jbuilder" => "json.partial! 'books/book', json: 5",
  "books/from_erb.html.erb" => "<%= render template: 'books/show', formats: [:json], locals: { json: Jbuilder.new } %>"
}
require "action_view/testing/resolvers"
view = ->(assigns = {}) { ActionView::Base.with_empty_template_cache.with_view_paths([ActionView::FixtureResolver.new(files)], assigns) }
KIND = []
kind = ->(name, in_view: view.(), **o) { KIND.clear; begin; in_view.render(**o); rescue Exception => e; KIND << e.class; end; puts "#{name.ljust(62)} #{KIND.map { |x| (Jbuilder === x) ? ((class << x; self; end).superclass) : x.inspect }.join(" | ")}" }
kind.("render template: show", template: "books/show", formats: [:json])
kind.("render template: show, locals: { json: 5 }", template: "books/show", formats: [:json], locals: { json: 5 })
kind.("render template: show, locals: { json: nil }", template: "books/show", formats: [:json], locals: { json: nil })
kind.("render template: show from ERB, locals: { json: Jbuilder.new }", template: "books/from_erb")
kind.("json.partial! 'books/book'", template: "books/by_partial", formats: [:json])
kind.("json.partial! template: 'books/show'", template: "books/by_template", formats: [:json])
kind.("json.partial! 'books/book', json: 5", template: "books/by_json", formats: [:json])
helped = view.(); def helped.json = 5
kind.("render template: show, a helper named json", in_view: helped, template: "books/show", formats: [:json])
