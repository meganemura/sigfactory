# frozen_string_literal: true

require "sigfactory"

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
