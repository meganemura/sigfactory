# frozen_string_literal: true

# Standalone experiment. Use ruby -I/path/to/checkout/lib with the
# sigfactory revision under review. Only the synthetic controller runs.
require "sigfactory"
require "action_controller"
require "action_controller/test_case"

module ResponseEscape
  FRAME = %i[binding eval instance_eval class_eval module_eval instance_exec class_exec module_exec
             send public_send __send__ method public_method define_method define_singleton_method].freeze

  def respond_to_formats(call, formats)
    blocks = super
    return blocks unless blocks && blocks.size > 1
    outer = blocks.first
    return [outer] unless outer.body.is_a?(Prism::StatementsNode)
    permitted = []
    outer.body.body.each do |stmt|
      next if stmt.is_a?(Prism::InstanceVariableWriteNode) &&
        %i[integer_node float_node string_node symbol_node true_node false_node nil_node].include?(stmt.value.type)
      return [outer] unless stmt.is_a?(Prism::CallNode) && !stmt.arguments && formats.include?(stmt.name.to_s)
      return [outer] unless stmt.receiver.is_a?(Prism::LocalVariableReadNode) && stmt.receiver.depth.zero?
      return [outer] unless stmt.receiver.name == outer.parameters.parameters.requireds.first.name
      permitted << stmt.receiver
      next unless stmt.block
      return [outer] unless stmt.block.is_a?(Prism::BlockNode) && !stmt.block.parameters
    end
    name = outer.parameters.parameters.requireds.first.name
    escape = outer.body.breadth_first_search do |n|
      (n.is_a?(Prism::CallNode) && FRAME.include?(n.name)) ||
        (n.is_a?(Prism::LocalVariableReadNode) && n.name == name && !permitted.include?(n))
    end
    escape ? [outer] : blocks
  end
end

def measure(texts, controllers, formats)
  blocks = texts.values.flat_map do |text|
    tree = Prism.parse(text)
    raise unless tree.success?
    Sigfactory::Outline.responded_blocks(tree.value, controllers, formats).to_a
  end
  names, global, = Sigfactory::Workspace.variable_sets(texts, responders: controllers)
  [blocks.size, blocks.sum { |b| Sigfactory::Outline.ivar_writes(b).size }, names.keys.sort, !!global]
end

def corpus(root)
  files = Dir.glob("{app,lib}/**/*.rb", base: root)
  raise "no files" if files.empty?
  texts = files.to_h { |f| [f, File.read(File.join(root, f))] }
  owners = texts.values.flat_map { |t| t.scan(/^\s*class\s+([\w:]+Controller)\b/).flatten }.to_set
  formats = Sigfactory::Outline::RESPONSE_FORMATS.reject { |f| Sigfactory::ClosedWorld.may_define?(texts, f) }.to_set
  [texts, owners, formats]
end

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
