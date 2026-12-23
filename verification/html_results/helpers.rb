# bin/rails runner helpers.rb [SEED]   (in a booted app)
# Calls each HTML helper of Action View with many values and prints what it gives beside a SafeBuffer or an exception.
require "json"
SEED = (ENV["SEED"] || 1).to_i; R = Random.new(SEED)
class Odd
  def initialize(text) = @text = text
  def to_s = @text
end
class Text < String
  def html_safe = "own"
end
class Quiet < String
  def to_s = self
end
order = Order.first || Order.create!(customer: Customer.create!(name: "a"), total: 5)
VALUES = [nil, false, true, "", "div", "a b", :div, :"data-x", 5, 1.5, [], ["a", nil, 1], [["b"], "<"], {}, { class: "x" }, { "data" => { a: 1, b: nil } }, { aria: { l: [1] } }, { method: :delete }, { method: "get" },
          { form: { class: "x" } }, { params: { a: [1, { b: 2 }] } }, { remote: true }, { multipart: true }, { authenticity_token: false }, { size: "1x2" }, { srcset: { "a.png" => "2x" } }, { model: false }, { scope: :x }, { url: "/" }, { url: false }, { url: "/", method: :put, local: false },
          "<b>".html_safe, "x".html_safe.tap(&:capitalize!), Odd.new("x"), Odd.new(nil), Odd.new(:x), Odd.new("<".html_safe), Odd.new(Text.new("t")), Text.new("t"), Quiet.new("q"), Order, order, Order.all, Time.now, /x/, -> { 1 }, Object.new, BasicObject, "/", "http://a.example", "a.png", :back, { controller: "cards", action: "show" }, 1..2].freeze
BLOCKS = [nil, nil, -> { nil }, -> { "x" }, -> { 5 }, -> { [1] }, ->(*x) { x }, -> { "<b>".html_safe }, -> { :a }, -> { false }].freeze
NAMES = { view: %i[tag content_tag link_to button_to image_tag raw safe_join form_with], text: %i[html_safe], builder: ActionView::Helpers::TagHelper::TagBuilder.public_instance_methods(false) - %i[tag_options] }.freeze
controller = ApplicationController.new; controller.request = ActionDispatch::TestRequest.create; controller.response = ActionDispatch::Response.new
def draw = VALUES[R.rand(VALUES.size)]
odd = Hash.new { |h, k| h[k] = {} }; runs = Hash.new(0); gave = Hash.new(0)
note = lambda do |place, args, block, value|
  runs[place] += 1
  next gave[place] += 1 if value.instance_of?(ActiveSupport::SafeBuffer)

  odd[place][value.class] ||= [args.map { (_1.inspect rescue "?")[0, 40] }.join(", "), block ? "block" : ""].join(" ")
end
quiet = ->(&run) { run.call rescue nil }
(ENV["COUNT"] || 60_000).to_i.times do
  view = controller.view_context if view.nil? || R.rand(200).zero?
  kind = R.rand(10) < 7 ? :view : R.rand(3).zero? ? :text : :builder
  name = NAMES[kind].sample(random: R); args = Array.new(R.rand(4)) { draw }; block = BLOCKS.sample(random: R)
  options = args.last.is_a?(Hash) && args.last.keys.all?(Symbol) && R.rand(2).zero? ? args.pop : {}
  args, options = [], VALUES.grep(Hash).select { _1.keys.all?(Symbol) }.sample(random: R).merge(VALUES.grep(Hash).select { _1.keys.all?(Symbol) }.sample(random: R)) if name == :form_with
  on = { view:, text: draw, builder: view.tag }[kind]
  next if kind == :text && !on.is_a?(String)
  begin
    value = block ? on.public_send(name, *args, **options, &block) : on.public_send(name, *args, **options)
  rescue StandardError, NotImplementedError
    runs["raised"] += 1; next
  end
  note.("#{kind}.#{kind == :builder ? "element" : name}", kind == :builder ? [name, *args] : [on.is_a?(String) ? on : "view", *args], block, value)
end
puts "seed #{SEED}: #{runs.values.sum} calls, #{runs.delete("raised")} raised"
runs.sort.each { |place, count| puts format("%-20s %6d returned, %6d a SafeBuffer%s", place, count, gave[place], odd[place].map { |c, how| "\n    #{c}: #{how}" }.join) }
puts "", "Classes and modules that define html_safe, or new for the two classes:"
ObjectSpace.each_object(Module) { |mod| puts "  #{mod.inspect[0, 60]} html_safe" if mod.instance_methods(false).include?(:html_safe) }
[ActiveSupport::SafeBuffer, ActionView::Helpers::TagHelper::TagBuilder].each { puts "  #{_1}.new from #{_1.method(:new).owner.inspect}" }
