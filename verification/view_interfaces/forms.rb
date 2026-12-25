# The parameters of a method that helper_method hands to the views, in the interface that a helper asks of them. The helper calls zq with an
# argument, which is right in Ruby in each form but the last two groups say which. A `check` line on zq is a false one, but in "wrong, an argument".
top = ->(body) { "class ZtopController < ActionController::Base\n  helper_method :zq\n  helper ZaskHelper\n#{body}\n  def show = render(inline: \"<%= zask %>\")\nend\n" }
sub = ->(body, base = "ZtopController") { "class ZsubController < #{base}\n#{body}\n  def index = render(inline: \"<%= zask %>\")\nend\n" }
ask = ->(call) { "module ZaskHelper\n  def zask = #{call}.to_s\nend\n" }
shop = lambda do |name, base, below, call, more = {}|
  [name, { "app/controllers/ztop_controller.rb" => top.(base), "app/controllers/zsub_controller.rb" => sub.(below), "app/helpers/zask_helper.rb" => ask.(call),
    "app/models/zplain.rb" => "class Zplain\n  def zone = 1\nend\n" }.merge(more), "Zplain"]
end
none = "  private def zq = 1"
[
  shop.("right, no argument", none, "", "zq"),
  shop.("wrong, an argument", none, "", "zq(true)"),
  shop.("a class below takes one", none, "  private def zq(deep = false) = deep ? 2 : 1", "(controller_name == \"zsub\" ? zq(true) : zq)"),
  shop.("a class below declares it again", none, "  helper_method :zq\n  private def zq(deep = false) = deep ? 2 : 1", "(controller_name == \"zsub\" ? zq(true) : zq)"),
  shop.("a class below by define_method", none, "  define_method(:zq) { |deep = false| deep ? 2 : 1 }", "(controller_name == \"zsub\" ? zq(true) : zq)"),
  shop.("a module mixed in ahead", none, "  prepend Zdeep", "(controller_name == \"zsub\" ? zq(true) : zq)", { "app/models/zdeep.rb" => "module Zdeep\n  def zq(deep = false) = deep ? 2 : 1\nend\n" }),
  shop.("a class below, a keyword", none, "  private def zq(deep: false) = deep ? 2 : 1", "(controller_name == \"zsub\" ? zq(deep: true) : zq)"),
  shop.("a class below, a block", none, "  private def zq(&run) = run ? run.call : 1", "(controller_name == \"zsub\" ? zq { 3 } : zq)"),
  shop.("a class below, by an alias", none, "  private def zdeep(deep = false) = deep ? 2 : 1\n  alias_method :zq, :zdeep", "(controller_name == \"zsub\" ? zq(true) : zq)"),
  shop.("the helper module answers first", none, "  helper Zfirst", "(controller_name == \"zsub\" ? zq(true) : zq)", { "app/helpers/zfirst.rb" => "module Zfirst\n  def zq(deep = false) = deep ? 2 : 1\nend\n" }),
  shop.("every view takes one", "  private def zq(deep = false) = deep ? 2 : 1", "", "zq(true)"),
  shop.("a page gives the view one", none, "  before_action { view_context_class.define_method(:zq) { |deep = false| deep ? 2 : 1 } }", "(controller_name == \"zsub\" ? zq(true) : zq)")
]
