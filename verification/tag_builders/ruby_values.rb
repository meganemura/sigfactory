# The run-time values of the forms with a wrong type, with the shop's Rails.
require "action_controller"; require "action_mailer"; require "action_view"
class TagKit; def initialize(*) = nil; def div(*) = 7; def content_tag_string(*) = 7; def tag_options(*) = nil; def tag(*) = self; end
module MoneyHelper
  def el = tag.div("Paid"); def bare = tag; def named = tag("br"); def note = content_tag(:p, "Paid")
end
ActionView::Base.include(MoneyHelper)
def view(a = {}) = ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([]), a, nil)
def show(n, o) = puts("#{n}: " + %i[el bare named note].map { |m| "#{m}=#{(v = o.public_send(m)).class} #{v.is_a?(TagKit) ? "" : v.to_s[0,20]}" rescue "#{m}=#{$!.class}" }.join(", "))
puts ActionView.version
show "00 plain", view
show "12 new assigns", view("tag_builder" => TagKit.new)
show "10 assign", view.tap { _1.assign("tag_builder" => TagKit.new) }
class PagesController < ActionController::Base
  def view_assigns = super.merge("tag_builder" => TagKit.new)
end
class PlainController < ActionController::Base; end
puts "11 render assigns: " + PlainController.render(inline: "<%= el %>|<%= bare.class %>|<%= note %>", assigns: { tag_builder: TagKit.new })
puts "13 view_assigns: " + PagesController.render(inline: "<%= el %>|<%= bare.class %>|<%= note %>")
module Hand; def self.included(c) = c.class_eval { delegate :tag, to: :kit; def kit = TagKit.new }; end
class C57; include Hand; end
show "57/80 extend", C57.new.extend(MoneyHelper)
class C86; include Hand; def initialize = singleton_class.include(MoneyHelper); end
show "86", C86.new
class C8a; include Hand; def self.loud = include(MoneyHelper); end
C8a.loud; show "8a (delegate in the class's own line)", C8a.new
class D8a; delegate :tag, to: :kit; def kit = TagKit.new; def self.loud = include(MoneyHelper); end
D8a.loud; show "8a direct", D8a.new
class C58 < ActionView::Base; delegate :tag, to: :kit; def kit = TagKit.new; end
show "58", C58.with_empty_template_cache.new(ActionView::LookupContext.new([]), {}, nil)
ActionView::Helpers::TagHelper::TagBuilder.class_eval { private :div; def method_missing(*, **) = 7 }
show "7i", view
