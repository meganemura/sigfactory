# frozen_string_literal: true

# Standalone experiment. Use ruby -I/path/to/checkout/lib with the
# sigfactory revision under review. Only the synthetic controller runs.
require "sigfactory"
require "action_controller"
require "action_controller/test_case"

require_relative "response_screen"

source = <<~SOURCE
  class ParcelController < ActionController::Base
    def index(other)
      respond_to do |format|
        format.html { @tag = 1 }
        format.format = Mime[:html]
        other.singleton_class.define_method(:play, format.response)
        other.play
      end
    end
  end
SOURCE
eval(source)
c = ParcelController.new
c.set_request! ActionController::TestRequest.create(ParcelController)
c.set_response! ActionDispatch::TestResponse.new
other = Object.new
c.index(other)
raise unless [c, other].all? { |o| o.instance_variable_get(:@tag) == 1 }
texts = { "example.rb" => source }
raise if %w[respond_to custom response html].any? { |n| Sigfactory::ClosedWorld.may_define?(texts, n) }
fixture = [texts, Set["ParcelController"], Set["html"]]
inner_source = <<~SOURCE
  class BoxController < ActionController::Base
    def index(other)
      respond_to do |format|
        format.html do
          @tag = 1
          other.singleton_class.define_method(:play, eval("format").response) unless equal?(other)
        end
      end
      other.play
    end
  end
SOURCE
eval(inner_source)
box = BoxController.new
box.set_request! ActionController::TestRequest.create(BoxController)
box.set_response! ActionDispatch::TestResponse.new
another = Object.new
box.index(another)
raise unless [box, another].all? { |o| o.instance_variable_get(:@tag) == 1 }
inner = [{"inner.rb" => inner_source}, Set["BoxController"], Set["html"]]
raise if %w[respond_to custom response html].any? { |n| Sigfactory::ClosedWorld.may_define?(inner.first, n) }
p inner_initial: measure(*inner)
target = corpus(ARGV.first) if ARGV.first
before = measure(*target) if target
p initial: measure(*fixture)
Sigfactory::Outline.singleton_class.prepend(ResponseEscape)
[fixture, inner].each do |sample|
  result = measure(*sample)
  raise unless result[2].include?("@tag") || result[3]
end
{
  "format.html { @tag = 1 }" => false,
  "format.html { @tag = 1 }; format.json" => false,
  "format.html { @tag = 1 }; save(format)" => true,
  "format.html { @tag = 1; save(format) }" => true,
  "format.html { |variant| @tag = 1 }" => true,
  'format.html { @tag = 1; eval("format") }' => true,
  "format.html { @tag = 1; binding }" => true,
  "format.html { @tag = 1 }; format.any" => true
}.each do |body, veto|
  sample = "class ParcelController; def index; respond_to { |format| #{body} }; end; end"
  check = measure({"sample.rb" => sample}, fixture[1], fixture[2])
  raise body unless (check[2].include?("@tag") || check[3]) == veto
end
if target
  after = measure(*target)
  p counts: target.map(&:size), before: before[0,2], after: after[0,2], same_vetoes: before.drop(2) == after.drop(2)
end
